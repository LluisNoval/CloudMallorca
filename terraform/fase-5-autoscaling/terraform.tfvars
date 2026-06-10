aws_region   = "us-east-1"
environment  = "learner-lab"
project_name = "wordpress-ha"

# ─── Valors de Fase 1 ─────────────────────────────────────────
vpc_id             = "vpc-0b351957dbe95ffc7"
private_subnet_ids = ["subnet-04371682d588f1dbf","subnet-073ca2f9a23cc79a5"]
ec2_sg_id          = "sg-0e25c516d34b8b73b"

# ─── Valors de Fase 2 ─────────────────────────────────────────
target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:090158036394:targetgroup/wordpress-ha-tg/079535445689c9c5"
alb_dns_name     = "wordpress-ha-alb-171179685.us-east-1.elb.amazonaws.com"
rds_cluster_id   = "wordpress-db"
db_host          = "wordpress-db.cluster-cos0xidjatfv.us-east-1.rds.amazonaws.com"
db_name          = "wordpressdb01"
db_master_user   = "admin"
db_secret_arn    = "arn:aws:secretsmanager:us-east-1:090158036394:secret:wordpress-ha/rds/master-password-U7KKtI"

# ─── Launch Template ──────────────────────────────────────────
ami_id        = "ami-08e6829e013be2292"
instance_type = "t3.micro"
key_name      = ""

# ─── Auto Scaling Group ───────────────────────────────────────
desired_capacity          = 2
min_size                  = 1
max_size                  = 4
health_check_grace_period = 300

# ─── Scaling Policies ─────────────────────────────────────────
cpu_target_high    = 70
cpu_target_low     = 30
scale_out_cooldown = 300
scale_in_cooldown  = 300
