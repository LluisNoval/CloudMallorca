aws_region   = "us-east-1"
environment  = "learner-lab"
project_name = "wordpress-ha"

# ─── Valors de Fase 1 (substituir pels outputs reals) ─────────
# Obtenir-los amb: cd ../fase-1-nginx && terraform output
vpc_id             = "vpc-0b351957dbe95ffc7"
public_subnet_ids  = ["subnet-07e607426794e6fad","subnet-02b73fb1b273fb4d6"]
private_subnet_ids = ["subnet-04371682d588f1dbf","subnet-073ca2f9a23cc79a5"]
alb_sg_id          = "sg-05331116d0b5c93ca"
ec2_sg_id          = "sg-0e25c516d34b8b73b"
rds_sg_id          = "sg-01544bb55fbfc042d"

# ─── RDS Aurora ───────────────────────────────────────────────
db_name            = "wordpressdb01"
db_master_user     = "admin"
db_instance_class  = "db.t3.medium"
db_engine_version  = "8.0.mysql_aurora.3.04.0"

# ─── EC2 WordPress ────────────────────────────────────────────
wordpress_instance_type = "t3.micro"
ami_id                  = "ami-08e6829e013be2292"
key_name                = ""

# ─── ALB ──────────────────────────────────────────────────────
health_check_path = "/wp-login.php"
