# Highly Available Web App on AWS using Terraform

## Overview

In this project I deployed a highly available Nginx web application on AWS using Terraform.

I created a VPC with public and private subnets across two Availability Zones. An internet-facing Application Load Balancer receives the traffic and sends it to EC2 instances running Nginx in the private subnets. The instances are managed by an Auto Scaling Group, so if one instance fails, a new one is launched automatically.

Everything is created with Terraform code, so I can build and destroy the whole setup with a few commands instead of clicking in the AWS Console.

## Architecture

```text
                      Internet
                          |
                  Internet Gateway
                          |
        Application Load Balancer (port 80)
           /                          \
 Public subnet 1                 Public subnet 2
 (ALB, NAT Gateway 1)            (ALB, NAT Gateway 2)
          |                              |
 Private subnet 1                Private subnet 2
 EC2 (Nginx)                     EC2 (Nginx)
        \                              /
         Auto Scaling Group (min 2, max 4)
```

The project runs in the Mumbai region (`ap-south-1`) across two Availability Zones. The region is set with a variable and the Availability Zones are picked using a Terraform data source, so I did not hardcode the zone names.

### Components

- **VPC:** custom VPC, the CIDR block comes from a variable (`10.0.0.0/16`).
- **Public subnets:** two subnets that hold the Application Load Balancer and the NAT Gateways.
- **Private subnets:** two subnets that hold the EC2 instances.
- **Internet Gateway:** gives internet access to the public subnets.
- **NAT Gateways:** one in each Availability Zone. They let the private instances go out to the internet for package installation, but nobody can connect to the instances from outside.
- **Application Load Balancer:** receives HTTP requests on port 80 and forwards them to healthy instances.
- **Target Group:** does health checks on the `/` path.
- **Launch Template and Auto Scaling Group:** launches Amazon Linux 2023 instances with Nginx installed using user data. The group keeps a minimum of 2 and a maximum of 4 instances and uses the load balancer health check, so unhealthy instances are replaced.
- **Security Groups:** control which traffic is allowed.
- **IAM role for SSM:** lets me connect to the instances using Session Manager.
- **S3 backend:** stores the Terraform state remotely.

## Network Design

I did not write the subnet CIDRs by hand. They are generated from the VPC CIDR using the `cidrsubnet()` function, so if I change the VPC range the subnets change with it.

| Resource | CIDR | Availability Zone |
|---|---|---|
| VPC | `10.0.0.0/16` | Mumbai |
| Public Subnet 1 | `10.0.1.0/24` | first AZ |
| Public Subnet 2 | `10.0.2.0/24` | second AZ |
| Private Subnet 1 | `10.0.11.0/24` | first AZ |
| Private Subnet 2 | `10.0.12.0/24` | second AZ |

The subnets, NAT Gateways and private route tables are created with `for_each`, so I did not copy and paste the same resource many times.

Each private subnet has its own route table that sends internet traffic to the NAT Gateway in the same Availability Zone. That way, if one zone has a problem, the other zone still works on its own.

### Traffic Flow

1. A user sends an HTTP request to the ALB DNS name.
2. The ALB receives it through the public subnets.
3. The ALB forwards it to a healthy EC2 instance in the target group.
4. Nginx handles the request and sends the response back through the ALB.

The EC2 instances have no public IP addresses and cannot be reached directly from the internet. The NAT Gateways are only used for outbound traffic from the private instances.

## Security Configuration

- The ALB security group allows inbound HTTP on port 80 from anywhere.
- The ALB security group allows outbound traffic only to the EC2 security group on port 80.
- The EC2 security group allows inbound HTTP on port 80 only from the ALB security group.
- The EC2 security group allows outbound traffic only on port 443, which is enough for package downloads and SSM.
- There is no SSH and no key pair. I connect to the instances with AWS Systems Manager Session Manager, using an IAM role with the `AmazonSSMManagedInstanceCore` policy.
- The AMI ID is a variable, so the image only changes when I change it myself.

## Self Healing

The Auto Scaling Group uses the ALB health check (`health_check_type = "ELB"`). To test this, I terminated one instance from the EC2 console. The Auto Scaling Group launched a new instance and the target group became healthy again without me running Terraform.

## Remote State

The Terraform state is stored in an S3 bucket. The bucket has versioning turned on, encryption enabled and public access blocked. State locking is enabled with `use_lockfile`, so two people cannot apply at the same time.

The bucket is created separately from the `backend` folder, because the bucket must already exist before Terraform can use it as a backend.

## Terraform Resources Used

- `aws_vpc`, `aws_subnet`, `aws_internet_gateway`
- `aws_eip`, `aws_nat_gateway`
- `aws_route_table`, `aws_route_table_association`
- `aws_security_group`, `aws_vpc_security_group_ingress_rule`, `aws_vpc_security_group_egress_rule`
- `aws_lb`, `aws_lb_listener`, `aws_lb_target_group`
- `aws_launch_template`, `aws_autoscaling_group`
- `aws_iam_role`, `aws_iam_role_policy_attachment`, `aws_iam_instance_profile`
- `aws_s3_bucket` and related resources for the remote state

## Project Structure

```text
aws-alb-asg-project/
├── backend/
│   └── main.tf              # creates the S3 bucket for remote state
├── main.tf                  # VPC, NAT, security groups, ALB, Auto Scaling Group, IAM
├── locals.tf                # maps used with for_each (subnets, NAT, route tables)
├── variables.tf
├── providers.tf
├── user_data.sh             # installs and starts Nginx and the SSM agent
├── terraform.tfvars.example
├── .terraform.lock.hcl
└── README.md
```

## Prerequisites

- An AWS account
- AWS CLI configured with credentials
- Terraform 1.10 or newer
- Git

## Deployment

Clone the repository:

```bash
git clone https://github.com/kpatil-dev/aws-alb-asg-project.git
cd aws-alb-asg-project
```

Create the S3 bucket for the state (only needed once):

```bash
cd backend
terraform init
terraform apply
cd ..
```

Create your variables file and set a valid Amazon Linux 2023 AMI ID for your region:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Deploy:

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

After the apply finishes, get the load balancer URL and open it in a browser:

```bash
terraform output alb_url
```

Refreshing the page shows which server answered the request.

To connect to a server, go to the EC2 console, select the instance, click Connect and choose Session Manager.

## Cleanup

NAT Gateways, the load balancer and EC2 instances are charged by the hour, so I destroy everything after testing:

```bash
terraform destroy
```

The state bucket in the `backend` folder is destroyed separately, after the main project.

## What I Learned

- How to build a VPC with public and private subnets across two Availability Zones.
- How route tables, the Internet Gateway and NAT Gateways decide if a subnet is public or private.
- How to avoid hardcoding by using variables, data sources, `cidrsubnet()` and `for_each`.
- How security groups work and why outbound rules should also be restricted.
- How an Auto Scaling Group with load balancer health checks replaces a failed server.
- How to access private servers using Session Manager instead of SSH.
- Why Terraform state should be stored remotely with locking and versioning.
- How to debug an unhealthy target in the ALB target group.
