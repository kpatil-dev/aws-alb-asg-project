resource "aws_vpc" "vpc_local_name" {
  cidr_block = var.vpc_cidr

  enable_dns_hostnames = true # (optional) gives ur ec2 public dns names not required here 
  enable_dns_support   = true # if not given it is default true...

  instance_tenancy = "default"

  tags = { # tags are not required it is optional
    Name        = "${var.project_name}-vpc"
    Environment = "learning"
    Project     = var.project_name

  }

}
data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_subnet" "public_subnet1" {
  vpc_id                  = aws_vpc.vpc_local_name.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
  tags = {
    Name = "Public_subnet1"
  }
}


resource "aws_subnet" "public_subnet2" {
  vpc_id                  = aws_vpc.vpc_local_name.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 2)
  availability_zone       = data.aws_availability_zones.available.names[1]
  map_public_ip_on_launch = true
  tags = {
    Name = "Public_subnet2"
  }
}
resource "aws_subnet" "private_subnet1" {
  vpc_id            = aws_vpc.vpc_local_name.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 11)
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "private_subnet1"
  }
}
resource "aws_subnet" "private_subnet2" {
  vpc_id            = aws_vpc.vpc_local_name.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 12)
  availability_zone = data.aws_availability_zones.available.names[1]
  tags = {
    Name = "private_subnet2"
  }
}
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.vpc_local_name.id

  tags = {
    Name = "ALB-igw"
  }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.vpc_local_name.id

  tags = {
    Name = "ALB-public-rt"
  }

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

}

resource "aws_route_table_association" "public_subnet1_association" {
  subnet_id      = aws_subnet.public_subnet1.id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_route_table_association" "public_subnet2_association" {
  subnet_id      = aws_subnet.public_subnet2.id
  route_table_id = aws_route_table.public_rt.id

}
resource "aws_eip" "nat_ip1" {
  domain = "vpc"
}
resource "aws_eip" "nat_ip2" {
  domain = "vpc"
}

resource "aws_nat_gateway" "NAT1" {
  allocation_id = aws_eip.nat_ip1.id
  subnet_id     = aws_subnet.public_subnet1.id
  # Inside NAT1
depends_on = [
  aws_route_table_association.public_subnet1_association
]
  tags = {
    Name = "gw NAT1"
  }
}
  
resource "aws_nat_gateway" "NAT2" {
  allocation_id = aws_eip.nat_ip2.id
  subnet_id     = aws_subnet.public_subnet2.id
  # Inside NAT2
depends_on = [
  aws_route_table_association.public_subnet2_association
]
  tags = {
    Name = "gw NAT2"
  }
} 

resource "aws_route_table" "private_rt1" {
  vpc_id = aws_vpc.vpc_local_name.id

  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.NAT1.id
  }
}
resource "aws_route_table" "private_rt2"     { 
  vpc_id = aws_vpc.vpc_local_name.id
  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.NAT2.id
  }
}
resource "aws_route_table_association" "private_asso_1" {
  subnet_id      = aws_subnet.private_subnet1.id
  route_table_id = aws_route_table.private_rt1.id
}
resource "aws_route_table_association" "private_asso_2" {
  subnet_id      = aws_subnet.private_subnet2.id
  route_table_id = aws_route_table.private_rt2.id
}

resource "aws_security_group" "alb_security_grp" {
  name        = "allow_http"
  description = "Allow http inbound traffic and all outbound traffic"
  vpc_id      = aws_vpc.vpc_local_name.id

  tags = {
    Name = "allow_http"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_http_ipv4" {
  security_group_id = aws_security_group.alb_security_grp.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
}
resource "aws_vpc_security_group_egress_rule" "allow_all_outbound_traffic_ipv4" {
  security_group_id = aws_security_group.alb_security_grp.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all protocols
}

resource "aws_security_group" "ec2_security_grp" {
  name        = "allow_http from alb only"
  description = "Allow http inbound traffic and all outbound traffic"
  vpc_id      = aws_vpc.vpc_local_name.id

  tags = {
    Name = "allow_http from alb_sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_http_fromalb_ipv4" {
  security_group_id = aws_security_group.ec2_security_grp.id
  referenced_security_group_id = aws_security_group.alb_security_grp.id
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
}
resource "aws_vpc_security_group_egress_rule" "allow_all_ec2_outbound_traffic_ipv4" {
  security_group_id = aws_security_group.ec2_security_grp.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all protocols
}
#here also ssh ingress rule can be added from your bastion host sg 


resource "aws_lb_target_group" "alb_target_grp" {
  name     = "tf-alb-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.vpc_local_name.id
  health_check {
    path = "/"
  } # Health checks are enabled by default.
    # AWS default health-check settings are sufficient for this project,
    # so custom health-check arguments are not specified.
}
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"] #al = amazon linux 2023 x86_64 arch
  }
}

resource "aws_instance" "ec2_private_1" {
  ami           = data.aws_ami.amazon_linux.id 
  #ami           = "ami-004e6f1b426175979" if i can copy paste from aws console (access) then i can directly put that id in instance block...
  instance_type = "t3.micro"
  subnet_id = aws_subnet.private_subnet1.id
  associate_public_ip_address = false
  vpc_security_group_ids = [ aws_security_group.ec2_security_grp.id ]
   user_data = <<-EOF
  #!/bin/bash
  dnf update -y
  dnf install -y nginx
   echo "<h1>Response from Server 1</h1>" > /usr/share/nginx/html/index.html
  systemctl enable nginx
  systemctl start nginx
  EOF
  depends_on = [
  aws_route_table_association.private_asso_1
   ]
   tags = {
    Name = "private-ec2-1"
  }
}
 
output "aws_ami" {
  value = data.aws_ami.amazon_linux.id
  
}

resource "aws_instance" "private_ec2_2" {
  ami = data.aws_ami.amazon_linux.id  # dont use "" beacuse here not providing value just refrencing to other resource , if here provide direct ami id then have to use ami = "ami-0123456789abcdef0" (hardcoded) like that
  instance_type = "t3.micro"   # "" use only when ur providing string value 
  subnet_id = aws_subnet.private_subnet2.id
  associate_public_ip_address = false 
  vpc_security_group_ids = [ aws_security_group.ec2_security_grp.id ]
   
   user_data = <<-EOF
  #!/bin/bash
  dnf update -y
  dnf install -y nginx
  echo "<h1>Response from Server 2</h1>" > /usr/share/nginx/html/index.html
  systemctl enable nginx
  systemctl start nginx
  EOF 
#insted of this also can use user_data = file("path of the file.sh") in which script is written 
  depends_on = [
  aws_route_table_association.private_asso_2
]
  tags = {
    Name = "private-ec2-2"
  }
}

resource "aws_lb_target_group_attachment" "ec2_1_tg"{
  target_group_arn = aws_lb_target_group.alb_target_grp.arn
  target_id = aws_instance.ec2_private_1.id
}
 
resource "aws_lb_target_group_attachment" "ec2_2_tg" {
  target_group_arn = aws_lb_target_group.alb_target_grp.arn
  target_id        = aws_instance.private_ec2_2.id
  port             = 80  #given not given no pb here because mentoned in target group
}
resource "aws_lb" "alb_for_ec2" {
  name               = "alb-for-ec2"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_security_grp.id]
  subnets            = [aws_subnet.public_subnet1.id , aws_subnet.public_subnet2.id] 
   #here in documentation for expression is use
   # but in this project dont declare this subnets in one public resource 
    #of sunets thats why can use that here and used simple method.
}

resource "aws_lb_listener" "alb_listener" {
  load_balancer_arn = aws_lb.alb_for_ec2.arn
  port = "80"
  protocol = "HTTP"
  default_action {
    type = "forward"
    target_group_arn = aws_lb_target_group.alb_target_grp.arn
  }
  
}
output "alb_url" {
  value = "http://${aws_lb.alb_for_ec2.dns_name}"
}




                                        