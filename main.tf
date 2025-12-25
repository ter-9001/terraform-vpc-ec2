# 1. Provider (AWS)
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Data Source to find the most recent AMI ID for Ubuntu 22.04 LTS in region us-east-1
data "aws_ami" "ubuntu" {
  most_recent = true
  filter {
    name    = "name"
    # The name pattern for Ubuntu Server 22.04 LTS
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
  filter {
    name    = "virtualization-type"
    values = ["hvm"]
  }
  owners = ["099720109477"] # Canonical Account ID (Ubuntu)
}

provider "aws" {
  region = "us-east-1" # Change to the region you configured in 'aws configure', e.g., sa-east-1
}

# 2. Create a VPC
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "MyProjectVPC"
  }
}

# 3. Public Subnet (the 'house' of the EC2)
resource "aws_subnet" "public" {
  vpc_id          = aws_vpc.main.id
  # Using cidrsubnet to calculate the 1st /24 block (256 IPs) from the /16
  cidr_block      = cidrsubnet(aws_vpc.main.cidr_block, 8, 0)
  map_public_ip_on_launch = true # ESSENTIAL: Allows public IP for the EC2
  availability_zone = "us-east-1a" # Specify an AZ in your region
  tags = {
    Name = "PublicSubnet-A"
  }


}

# 4. Create the Internet Gateway (IGW)
resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.main.id # Attach the IGW to the VPC
  tags = {
    Name = "VPCGateway"
  }
}

# 5. Create the Route Table and associate it with the Subnet
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  # Route to the Internet (0.0.0.0/0) through the IGW
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gw.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}


# 6. Create the Security Group (Instance Firewall)
resource "aws_security_group" "ssh_web_sg" {
  # The SG is associated with the VPC we created in block 2
  vpc_id = aws_vpc.main.id

  name          = "devops_ssh_web_access"
  description = "Allow SSH (22) and HTTP (80) inbound traffic from anywhere"

  # Ingress Rule for SSH (Port 22)
  ingress {
    description = "Allow SSH from anywhere (0.0.0.0/0)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Ingress Rule for HTTP (Port 80)
  ingress {
    description = "Allow HTTP from anywhere (0.0.0.0/0)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Egress Rule - Default: allows all outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "SSH-Web-SG"
  }
}


# 7. Create the EC2 Instance (Your Ubuntu Server)
resource "aws_instance" "web_server" {
  # AMI ID for Ubuntu 22.04 LTS in us-east-1 (N. Virginia)
  ami             = data.aws_ami.ubuntu.id
  instance_type = "t2.micro"

  # Launch in the public Subnet created in block 3
  subnet_id = aws_subnet.public.id

  # Associate the Security Group created in block 6
  vpc_security_group_ids = [aws_security_group.ssh_web_sg.id]

  # Name of the SSH key you have in AWS
  key_name = "mykeys-2" # **CHANGE THIS VALUE!**
  tags = {
    Name = "Ubuntu-WebServer-TF"
  }
}

# 8. Export the Public IP (Output) of the EC2
output "public_ip" {
  description = "Public IP address of the EC2 instance"
  value       = aws_instance.web_server.public_ip
}
