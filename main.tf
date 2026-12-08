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

resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id = aws_vpc.vpc_local_name.id

  cidr_block = cidrsubnet(
    var.vpc_cidr,
    8,
    each.value.netnum
  )

  availability_zone = data.aws_availability_zones.available.names[each.value.az_index]

  map_public_ip_on_launch = each.value.is_public

  tags = {
    Name = each.value.subnet_name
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


resource "aws_route_table_association" "public" {
  for_each = toset([
    "public_subnet1",
    "public_subnet2"
  ])

  subnet_id      = aws_subnet.this[each.value].id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_eip" "this" {
  for_each = local.nat_gateways

  domain = "vpc"
}

resource "aws_nat_gateway" "this" {
  for_each = local.nat_gateways

  allocation_id = aws_eip.this[each.key].id

  subnet_id = aws_subnet.this[
    each.value.public_subnet_key
  ].id

  # Preserve the original dependency on public route associations.
  depends_on = [
  aws_route_table_association.public
 ]

  tags = {
    Name = each.value.nat_name
  }
}

resource "aws_route_table" "private" {
  for_each = local.private_route_tables

  vpc_id = aws_vpc.vpc_local_name.id

  route {
    cidr_block = "0.0.0.0/0"

    nat_gateway_id = aws_nat_gateway.this[
      each.value.nat_gateway_key
    ].id
  }
}
resource "aws_route_table_association" "private" {
  for_each = local.private_route_tables

  subnet_id = aws_subnet.this[each.value.subnet_key].id

  route_table_id = aws_route_table.private[each.key].id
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

resource "aws_lb" "alb_for_ec2" {
  name               = "alb-for-ec2"
  internal           = false
  load_balancer_type = "application"
  
  
  security_groups    = [aws_security_group.alb_security_grp.id]
  
  subnets            = [aws_subnet.this["public_subnet1"].id , aws_subnet.this["public_subnet2"].id] 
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

resource "aws_launch_template" "web_server" {
  name_prefix = "${var.project_name}-"
  image_id = data.aws_ami.amazon_linux.id
  instance_type = var.instance_type

vpc_security_group_ids = [ aws_security_group.ec2_security_grp.id ]

user_data = filebase64("${path.module}/user_data.sh")
  
}

resource "aws_autoscaling_group" "web_asg" {
  name = "web-server-asg"
  max_size = 4
  min_size = 2
  desired_capacity = 2

  vpc_zone_identifier = [
  aws_subnet.this["private_subnet1"].id, 
  aws_subnet.this["private_subnet2"].id
  ] 

  target_group_arns = [aws_lb_target_group.alb_target_grp.arn]
  health_check_type = "ELB"  # for ALB and NLB , EC2 for ec2 checks 
  health_check_grace_period = 300 # this is time in sec. for check
  launch_template {
    id = aws_launch_template.web_server.id
    version = "$Latest"

  }
  depends_on = [
  aws_route_table_association.private ]
  
  tag {
    key = "name"
    value = "asg-web-server"
   propagate_at_launch = true  # means this tag also applies on new instances
  }
}



                                        