#Requires -Version 5.1
<#
.SYNOPSIS
    Deploy automatitzat de les 3 fases de WordPress HA a AWS Learner Lab.

.DESCRIPTION
    Executa fase-1-nginx, fase-2-wordpress-rds i fase-5-autoscaling en ordre,
    passant els outputs de cada fase com a inputs de la seguent.
    Mostra un resum de tots els outputs al final.

.PARAMETER SkipPhase1
    Salta la Fase 1 (si ja esta desplegada).

.PARAMETER SkipPhase2
    Salta la Fase 2 (si ja esta desplegada).

.PARAMETER DestroyAll
    Destrueix tota la infraestructura en ordre invers.

.EXAMPLE
    .\deploy-all.ps1
    .\deploy-all.ps1 -SkipPhase1
    .\deploy-all.ps1 -SkipPhase1 -SkipPhase2
    .\deploy-all.ps1 -DestroyAll
#>

param(
    [switch]$SkipPhase1,
    [switch]$SkipPhase2,
    [switch]$DestroyAll
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Continue"

# ---- Helpers de sortida -------------------------------------------------------
function Write-Header {
    param($msg)
    Write-Host ""
    Write-Host ("-" * 65) -ForegroundColor Cyan
    Write-Host "  $msg" -ForegroundColor Cyan
    Write-Host ("-" * 65) -ForegroundColor Cyan
}
function Write-Step { param($msg) Write-Host "  >> $msg" -ForegroundColor Yellow }
function Write-OK   { param($msg) Write-Host "  OK $msg" -ForegroundColor Green }
function Write-Fail {
    param($msg)
    Write-Host "  FAIL $msg" -ForegroundColor Red
    Write-Host "  Revisa el log: $LOG" -ForegroundColor Red
    exit 1
}
function Write-Info { param($msg) Write-Host "    $msg" -ForegroundColor Gray }

# ---- Rutes -------------------------------------------------------------------
$ROOT  = Split-Path -Parent $MyInvocation.MyCommand.Path
$FASE1 = Join-Path $ROOT "fase-1-nginx"
$FASE2 = Join-Path $ROOT "fase-2-wordpress-rds"
$FASE5 = Join-Path $ROOT "fase-5-autoscaling"
$LOG   = Join-Path $ROOT "deploy.log"
"Deploy iniciat: $(Get-Date)" | Out-File $LOG -Encoding utf8

# ---- Helpers Terraform -------------------------------------------------------
function Invoke-TF {
    param([string]$Dir, [string]$Cmd, [switch]$AutoApprove)

    # Usa Start-Process per evitar que PowerShell 5.1 tracti el stderr
    # de Terraform com a errors (NativeCommandError)
    $phaseLog = Join-Path $Dir "tf-${Cmd}.log"
    switch ($Cmd) {
        "init"    { $tfArgs = @("init", "-no-color") }
        "apply"   { $tfArgs = @("apply", "-var-file=terraform.tfvars", "-no-color") + $(if ($AutoApprove) { "-auto-approve" }) }
        "destroy" { $tfArgs = @("destroy", "-var-file=terraform.tfvars", "-no-color") + $(if ($AutoApprove) { "-auto-approve" }) }
    }

    $proc = Start-Process -FilePath "terraform" `
        -ArgumentList $tfArgs `
        -WorkingDirectory $Dir `
        -RedirectStandardOutput $phaseLog `
        -RedirectStandardError  "$phaseLog.err" `
        -NoNewWindow -PassThru -Wait

    # Afegir al log global
    if (Test-Path $phaseLog)         { Get-Content $phaseLog         | Out-File $LOG -Append -Encoding utf8 }
    if (Test-Path "$phaseLog.err")   { Get-Content "$phaseLog.err"   | Out-File $LOG -Append -Encoding utf8 }

    if ($proc.ExitCode -ne 0) {
        Write-Host ""
        Write-Host "  Error durant terraform $Cmd a $(Split-Path $Dir -Leaf):" -ForegroundColor Red
        if (Test-Path "$phaseLog.err") { Get-Content "$phaseLog.err" | Select-Object -Last 20 | ForEach-Object { Write-Host "  $_" -ForegroundColor Red } }
        throw "Terraform $Cmd ha fallat (exit code $($proc.ExitCode))"
    }
}

function Get-TFOutputs {
    param([string]$Dir)
    Push-Location $Dir
    try {
        $raw = terraform output -json -no-color 2>&1
        return $raw | ConvertFrom-Json
    }
    finally { Pop-Location }
}

function Get-TFOutputRaw {
    param([string]$Dir, [string]$Key)
    Push-Location $Dir
    try {
        return (terraform output -raw -no-color $Key 2>&1).Trim()
    }
    finally { Pop-Location }
}

function Set-TFVar {
    param([string]$File, [string]$Key, [string]$Value)
    $content = Get-Content $File -Raw -Encoding UTF8
    $content = $content -replace "(?m)^(\s*$Key\s*=\s*).*$", "`${1}$Value"
    [System.IO.File]::WriteAllText($File, $content, [System.Text.Encoding]::UTF8)
}

function Show-Outputs {
    param([string]$Dir, [string]$Title)
    Write-Header "Outputs: $Title"
    Push-Location $Dir
    try {
        $lines = terraform output -no-color 2>&1
        foreach ($line in $lines) {
            if ($line -match '^(\w+)\s*=\s*(.+)$') {
                $k = $Matches[1].PadRight(28)
                $v = $Matches[2].Trim('"')
                Write-Host "  $k" -NoNewline -ForegroundColor White
                Write-Host $v    -ForegroundColor Cyan
            }
        }
    }
    finally { Pop-Location }
}

# ==============================================================================
# DESTROY MODE
# ==============================================================================
if ($DestroyAll) {
    Write-Header "MODE DESTROY - Eliminant tota la infraestructura"
    Write-Host "  ATENCIO: S'eliminaran TOTS els recursos. Ctrl+C per cancel.lar (5s)..." -ForegroundColor Red
    Start-Sleep 5
    foreach ($fase in @($FASE5, $FASE2, $FASE1)) {
        $name = Split-Path $fase -Leaf
        if (Test-Path (Join-Path $fase ".terraform")) {
            Write-Step "Destruint $name..."
            Invoke-TF -Dir $fase -Cmd "destroy" -AutoApprove
            Write-OK "$name destruida"
        } else {
            Write-Info "$name no inicialitzat, saltant."
        }
    }
    Write-OK "Tota la infraestructura eliminada."
    exit 0
}

# ==============================================================================
# VERIFICACIONS PREVIES
# ==============================================================================
Write-Header "WordPress HA - Deploy Automatitzat - $(Get-Date -Format 'yyyy-MM-dd HH:mm')"

Write-Step "Verificant credencials AWS..."
try {
    $id = aws sts get-caller-identity --output json 2>&1 | ConvertFrom-Json
    Write-OK "Compte AWS: $($id.Account)"
    Write-OK "Usuari:     $($id.Arn.Split('/')[-1])"
} catch {
    Write-Fail "Credencials AWS no valides. Actualitza ~/.aws/credentials des del Learner Lab."
}

Write-Step "Verificant Terraform..."
try {
    $tfver = (terraform version -json 2>&1 | ConvertFrom-Json).terraform_version
    Write-OK "Terraform $tfver"
} catch {
    Write-Fail "Terraform no trobat. Instal.la'l des de https://developer.hashicorp.com/terraform/install"
}

# ---- AMI dinamica (sempre la mes recent d'Amazon Linux 2023) -----------------
Write-Step "Buscant la AMI mes recent d'Amazon Linux 2023 a us-east-1..."

$amiRaw = aws ec2 describe-images `
    --owners amazon `
    --filters "Name=name,Values=al2023-ami-2023*" "Name=architecture,Values=x86_64" "Name=state,Values=available" `
    --query "sort_by(Images, &CreationDate)[-1].{ImageId:ImageId,Name:Name}" `
    --output json 2>&1

$amiObj = $amiRaw | ConvertFrom-Json
$AMI_ID = $amiObj.ImageId
Write-OK "AMI: $AMI_ID  ($($amiObj.Name))"

foreach ($tvPath in @(
    (Join-Path $FASE1 "terraform.tfvars"),
    (Join-Path $FASE2 "terraform.tfvars"),
    (Join-Path $FASE5 "terraform.tfvars")
)) {
    Set-TFVar -File $tvPath -Key "ami_id" -Value "`"$AMI_ID`""
}

# ==============================================================================
# FASE 1 - VPC + Subredes + Security Groups + Nginx
# ==============================================================================
if (-not $SkipPhase1) {
    Write-Header "FASE 1 - VPC, Subredes, Security Groups, Nginx EC2"

    Write-Step "Inicialitzant Terraform..."
    Invoke-TF -Dir $FASE1 -Cmd "init"
    Write-OK "Init OK"

    Write-Step "Desplegant recursos... [~5-8 min]"
    Invoke-TF -Dir $FASE1 -Cmd "apply" -AutoApprove | Out-Null
    Write-OK "Fase 1 desplegada"

    Show-Outputs -Dir $FASE1 -Title "Fase 1 - VPC + Nginx"
} else {
    Write-Info "(-SkipPhase1) Fase 1 omesa, llegint outputs existents..."
}

# ---- Llegir outputs de Fase 1 i injectar a Fase 2 ----------------------------
Write-Step "Llegint outputs de Fase 1 i preparant Fase 2..."
$out1 = Get-TFOutputs -Dir $FASE1

$VPC_ID          = $out1.vpc_id.value
$PUBLIC_SUBNETS  = '["' + ($out1.public_subnet_ids.value  -join '","') + '"]'
$PRIVATE_SUBNETS = '["' + ($out1.private_subnet_ids.value -join '","') + '"]'
$ALB_SG_ID       = $out1.alb_sg_id.value
$EC2_SG_ID       = $out1.ec2_sg_id.value
$RDS_SG_ID       = $out1.rds_sg_id.value

$f2 = Join-Path $FASE2 "terraform.tfvars"
Set-TFVar -File $f2 -Key "vpc_id"            -Value "`"$VPC_ID`""
Set-TFVar -File $f2 -Key "public_subnet_ids"  -Value $PUBLIC_SUBNETS
Set-TFVar -File $f2 -Key "private_subnet_ids" -Value $PRIVATE_SUBNETS
Set-TFVar -File $f2 -Key "alb_sg_id"          -Value "`"$ALB_SG_ID`""
Set-TFVar -File $f2 -Key "ec2_sg_id"          -Value "`"$EC2_SG_ID`""
Set-TFVar -File $f2 -Key "rds_sg_id"          -Value "`"$RDS_SG_ID`""
Write-OK "terraform.tfvars Fase 2 actualitzat amb els IDs de Fase 1"

# ==============================================================================
# FASE 2 - WordPress + RDS Aurora + ALB + Target Group
# ==============================================================================
if (-not $SkipPhase2) {
    Write-Header "FASE 2 - WordPress + RDS Aurora MySQL + ALB"

    Write-Step "Inicialitzant Terraform..."
    Invoke-TF -Dir $FASE2 -Cmd "init"
    Write-OK "Init OK"

    Write-Step "Desplegant recursos... [~15-20 min, Aurora tarda ~10 min]"
    Invoke-TF -Dir $FASE2 -Cmd "apply" -AutoApprove | Out-Null
    Write-OK "Fase 2 desplegada"

    Show-Outputs -Dir $FASE2 -Title "Fase 2 - WordPress + RDS + ALB"
} else {
    Write-Info "(-SkipPhase2) Fase 2 omesa, llegint outputs existents..."
}

# ---- Llegir outputs de Fase 2 i injectar a Fase 5 ----------------------------
Write-Step "Llegint outputs de Fase 2 i preparant Fase 5..."
$out2       = Get-TFOutputs -Dir $FASE2
$SECRET_ARN = Get-TFOutputRaw -Dir $FASE2 -Key "db_secret_arn"

$TG_ARN      = $out2.target_group_arn.value
$ALB_DNS     = $out2.alb_dns_name.value
$RDS_CLUSTER = $out2.rds_cluster_id.value
$DB_HOST     = $out2.rds_cluster_endpoint.value
$DB_NAME     = $out2.db_name.value

$f5 = Join-Path $FASE5 "terraform.tfvars"
Set-TFVar -File $f5 -Key "vpc_id"            -Value "`"$VPC_ID`""
Set-TFVar -File $f5 -Key "private_subnet_ids" -Value $PRIVATE_SUBNETS
Set-TFVar -File $f5 -Key "ec2_sg_id"          -Value "`"$EC2_SG_ID`""
Set-TFVar -File $f5 -Key "target_group_arn"   -Value "`"$TG_ARN`""
Set-TFVar -File $f5 -Key "alb_dns_name"       -Value "`"$ALB_DNS`""
Set-TFVar -File $f5 -Key "rds_cluster_id"     -Value "`"$RDS_CLUSTER`""
Set-TFVar -File $f5 -Key "db_host"            -Value "`"$DB_HOST`""
Set-TFVar -File $f5 -Key "db_name"            -Value "`"$DB_NAME`""
Set-TFVar -File $f5 -Key "db_master_user"     -Value "`"admin`""
Set-TFVar -File $f5 -Key "db_secret_arn"      -Value "`"$SECRET_ARN`""
Write-OK "terraform.tfvars Fase 5 actualitzat amb els IDs de Fases 1+2"

# ==============================================================================
# FASE 5 - Auto Scaling Group + Aurora Multi-AZ
# ==============================================================================
Write-Header "FASE 5 - Auto Scaling Group + Aurora Reader (Multi-AZ)"

Write-Step "Inicialitzant Terraform..."
Invoke-TF -Dir $FASE5 -Cmd "init"
Write-OK "Init OK"

Write-Step "Desplegant recursos... [~12-15 min, Aurora reader tarda ~8 min]"
try {
    Invoke-TF -Dir $FASE5 -Cmd "apply" -AutoApprove
} catch {
    Write-Fail "Fase 5 ha fallat: $_"
}
Write-OK "Fase 5 desplegada"

Show-Outputs -Dir $FASE5 -Title "Fase 5 - ASG + Multi-AZ"

# ==============================================================================
# RESUM FINAL
# ==============================================================================
Write-Header "RESUM FINAL - Tota la infraestructura desplegada"

$out5      = Get-TFOutputs -Dir $FASE5
$nginxUrl  = "http://$($out1.nginx_public_ip.value)"
$wpUrl     = "http://$ALB_DNS"
$asgName   = $out5.asg_name.value
$ltId      = $out5.launch_template_id.value
$multiAz   = $out5.rds_multi_az_status.value

Write-Host ""
Write-Host "  ACCES WORDPRESS" -ForegroundColor Green
Write-Host ("  " + "-" * 50) -ForegroundColor DarkGray
Write-Host ("  " + "URL WordPress (via ALB)  : ") -NoNewline; Write-Host $wpUrl    -ForegroundColor Cyan
Write-Host ("  " + "URL Nginx (Fase 1)       : ") -NoNewline; Write-Host $nginxUrl -ForegroundColor Cyan

Write-Host ""
Write-Host "  BASE DE DADES AURORA" -ForegroundColor Green
Write-Host ("  " + "-" * 50) -ForegroundColor DarkGray
Write-Host ("  " + "Endpoint writer          : ") -NoNewline; Write-Host $DB_HOST  -ForegroundColor White
Write-Host ("  " + "Multi-AZ status          : ") -NoNewline; Write-Host $multiAz  -ForegroundColor White

Write-Host ""
Write-Host "  AUTO SCALING GROUP" -ForegroundColor Green
Write-Host ("  " + "-" * 50) -ForegroundColor DarkGray
Write-Host ("  " + "ASG Name                 : ") -NoNewline; Write-Host $asgName -ForegroundColor White
Write-Host ("  " + "Launch Template          : ") -NoNewline; Write-Host $ltId    -ForegroundColor White
Write-Host ("  " + "Scaling (CPU)            : ") -NoNewline; Write-Host "> 70% scale-out  |  < 30% scale-in" -ForegroundColor White

Write-Host ""
Write-Host "  PROPERS PASSOS" -ForegroundColor Yellow
Write-Host ("  " + "-" * 50) -ForegroundColor DarkGray
Write-Host "  1. Espera ~2-3 min que el User Data acabi d'instal.lar WordPress"
Write-Host "  2. Obre al navegador:  $wpUrl"
Write-Host "  3. Segueix l'assistent d'instal.lacio de WordPress"
Write-Host "  4. Per destruir tot:   .\deploy-all.ps1 -DestroyAll"
Write-Host ""
Write-OK "Deploy complet! Log: $LOG"
Write-Host ""
