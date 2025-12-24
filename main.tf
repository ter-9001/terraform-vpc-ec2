# 1. Provider (AWS) 
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Data Source for find the most recent ID da AMI for Ubuntu 22.04 LTS  in region us-east-1
data "aws_ami" "ubuntu" {
  most_recent = true
  filter {
    name   = "name"
    # O padrão de nome para o Ubuntu Server 22.04 LTS
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
  owners = ["099720109477"] # ID  Canonical Account (Ubuntu)
}

provider "aws" {
  region = "us-east-1" # Altere para a região que configurou no 'aws configure' , sa-east-1
}

# 2. Create a VPC 
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "MyProjectVPC"
  }
}

# 3. Public Subnet ( the 'house' of EC2) 
resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  # Usando cidrsubnet para calcular o 1º bloco /24 (256 IPs) do /16
  cidr_block = cidrsubnet(aws_vpc.main.cidr_block, 8, 0) 
  map_public_ip_on_launch = true # ESSENCIAL: Permite IP público para a EC2
  availability_zone = "us-east-1a" # Especifique uma AZ da sua região
  tags = {
    Name = "PublicSubnet-A"
  }
  

}

# 4. Criar o Internet Gateway (IGW)
resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.main.id # Anexar o IGW à VPC
  tags = {
    Name = "VPCGateway"
  }
}

# 5. Criar a Route Table e associá-la à Subnet
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  
  # Rota para a Internet (0.0.0.0/0) através do IGW
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gw.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}


# 6. Criar o Security Group (Firewall da Instância)
resource "aws_security_group" "ssh_web_sg" {
  # O SG é associado à VPC que criamos no bloco 2
  vpc_id = aws_vpc.main.id 
  
  name        = "devops_ssh_web_access"
  description = "Allow SSH (22) and HTTP (80) inbound traffic from anywhere"

  # Regra de Entrada (Ingress) para SSH (Porta 22)
  ingress {
    description = "Allow SSH from anywhere (0.0.0.0/0)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Regra de Entrada (Ingress) para HTTP (Porta 80)
  ingress {
    description = "Allow HTTP from anywhere (0.0.0.0/0)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Regra de Saída (Egress) - Padrão: permite todo o tráfego de saída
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


# 7. Criar a Instância EC2 (Seu servidor Ubuntu)
resource "aws_instance" "web_server" {
  # AMI ID para Ubuntu 22.04 LTS em us-east-1 (N. Virginia)
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t2.micro" 

  # Lançar na Subnet pública criada no bloco 3
  subnet_id = aws_subnet.public.id 
  
  # Associar o Security Group criado no bloco 6
  vpc_security_group_ids = [aws_security_group.ssh_web_sg.id] 
  
  # Nome da chave SSH que você tem na AWS
  key_name = "mykeys-2" # **MUDE ESTE VALOR!** 
  tags = {
    Name = "Ubuntu-WebServer-TF"
  }
}

# 8. Exportar a saída (Output) do IP público da EC2
output "public_ip" {
  description = "Public IP address of the EC2 instance"
  value       = aws_instance.web_server.public_ip
}
