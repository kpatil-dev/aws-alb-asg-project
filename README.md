# AWS Highly Available Nginx Application using Terraform

## Overview

This project demonstrates how to deploy a highly available web application on AWS using Terraform.

I built a VPC with public and private subnets across two Availability Zones. An internet-facing Application Load Balancer distributes incoming HTTP traffic between two EC2 instances running Nginx in private subnets.

The infrastructure is provisioned using Terraform, so it can be created and managed through code instead of configuring every resource manually in the AWS Console.

## Architecture

The infrastructure is deployed in the Mumbai region (`ap-south-1`) across two Availability Zones:

- `ap-south-1a`
- `ap-south-1b`

### Architecture components

- **VPC:** Custom VPC with CIDR block `10.0.0.0/16`.
- **Public subnets:** Two public subnets hosting the Application Load Balancer and NAT Gateways.
- **Private subnets:** Two private subnets hosting EC2 instances.
- **Internet Gateway:** Provides internet connectivity to public subnets.
- **NAT Gateways:** Two NAT Gateways, one in each Availability Zone, allowing private EC2 instances to access the internet for package installation and updates.
- **Application Load Balancer:** Internet-facing ALB that receives HTTP requests on port 80.
- **Target Group:** Registers both EC2 instances and performs health checks.
- **EC2 instances:** Two Amazon Linux 2023 instances running Nginx.
- **Security Groups:** Restrict inbound traffic so that EC2 instances accept HTTP traffic only from the ALB security group.

## Network Design

| Resource | CIDR / Configuration | Availability Zone |
|---|---|---|
| VPC | `10.0.0.0/16` | Mumbai |
| Public Subnet 1 | `10.0.1.0/24` | `ap-south-1a` |
| Public Subnet 2 | `10.0.2.0/24` | `ap-south-1b` |
| Private Subnet 1 | `10.0.11.0/24` | `ap-south-1a` |
| Private Subnet 2 | `10.0.12.0/24` | `ap-south-1b` |

### Traffic Flow

1. A user sends an HTTP request to the ALB DNS name.
2. The Application Load Balancer receives the request through the public subnets.
3. The ALB forwards the request to a healthy EC2 instance in the target group.
4. Nginx processes the request and returns the response.
5. The response is sent back to the user through the ALB.

The EC2 instances do not have public IP addresses and cannot be accessed directly from the internet.

NAT Gateways provide outbound internet connectivity for the private instances. They are not used for inbound application traffic.

## Load Balancer Testing

Both EC2 instances run Nginx with different index pages:

- Server 1: `Response from Server 1`
- Server 2: `Response from Server 2`

The ALB target group uses HTTP health checks on the `/` path to determine whether an instance can receive traffic.

By accessing the ALB DNS name in a browser and refreshing the page, I can verify that requests are being served by the registered healthy instances.

## Security Configuration

- ALB security group allows inbound HTTP traffic on port 80 from `0.0.0.0/0`.
- EC2 security group allows inbound HTTP traffic on port 80 only from the ALB security group.
- Both security groups allow outbound IPv4 traffic.
- EC2 instances are deployed in private subnets without public IP addresses.
- SSH access is not configured in this project.

## Terraform Resources Used

Some of the main Terraform resources used in this project:

- `aws_vpc`
- `aws_subnet`
- `aws_internet_gateway`
- `aws_eip`
- `aws_nat_gateway`
- `aws_route_table`
- `aws_route_table_association`
- `aws_security_group`
- `aws_vpc_security_group_ingress_rule`
- `aws_vpc_security_group_egress_rule`
- `aws_instance`
- `aws_lb`
- `aws_lb_listener`
- `aws_lb_target_group`
- `aws_lb_target_group_attachment`

An Amazon Linux 2023 AMI is selected dynamically using a Terraform data source.

EC2 user data is used to install and start Nginx automatically when instances launch.

## Project Structure

```text
aws-alb-asg-project/
│
├── main.tf
├── providers.tf
├── variables.tf
├── .gitignore
├── .terraform.lock.hcl
└── README.md
```

## Prerequisites

Before deploying the infrastructure, make sure you have:

- An AWS account
- AWS CLI configured with appropriate credentials
- Terraform installed
- Git installed

## Deployment

Clone the repository:

```bash
git clone https://github.com/kpatil-dev/aws-alb-asg-project.git
cd aws-alb-asg-project
```

Initialize Terraform:

```bash
terraform init
```

Validate the configuration:

```bash
terraform validate
```

Review the execution plan:

```bash
terraform plan
```

Apply the infrastructure:

```bash
terraform apply
```

After deployment, Terraform displays the ALB URL:

```bash
terraform output alb_url
```

Open the URL in a browser to access the Nginx application.

## Cleanup

AWS resources such as NAT Gateways, EC2 instances and the Application Load Balancer can incur charges.

After testing, destroy the infrastructure:

```bash
terraform destroy
```

Confirm the destruction when Terraform asks for approval.

## What I Learned

Through this project, I gained practical experience with:

- Building AWS VPC networking using Terraform.
- Working with public and private subnets across multiple Availability Zones.
- Configuring Internet Gateways and NAT Gateways.
- Understanding route tables and subnet associations.
- Configuring security groups and restricting traffic between resources.
- Deploying EC2 instances using Terraform and user data.
- Configuring an Application Load Balancer and target group.
- Understanding ALB health checks and troubleshooting unhealthy targets.
- Managing AWS infrastructure using Terraform lifecycle and dependency concepts.

 Limitations and Future Improvements

- Add HTTPS using AWS Certificate Manager.
- Configure Auto Scaling Groups for automatic instance replacement and scaling.
- Implement AWS Systems Manager Session Manager for secure instance administration.
- Add CloudWatch monitoring and alarms.
- Store Terraform state remotely using an S3 backend with state locking.