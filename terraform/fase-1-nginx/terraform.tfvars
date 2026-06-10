aws_region   = "us-east-1"
environment  = "learner-lab"
project_name = "wordpress-ha"

vpc_cidr             = "10.0.0.0/16"
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.20.0/24"]
availability_zones   = ["us-east-1a", "us-east-1b"]

instance_type = "t3.micro"
ami_id        = "ami-08e6829e013be2292"

# Deixar buit per no associar cap Key Pair
key_name = ""
