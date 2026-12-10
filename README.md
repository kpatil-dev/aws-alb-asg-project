# AWS Highly Available Web App with ALB and Auto Scaling (Terraform)

A highly available Nginx web application on AWS, built entirely with Terraform. Traffic enters through an Application Load Balancer and is served by an Auto Scaling Group of EC2 instances in private subnets across two Availability Zones.

This started as a basic ALB + 2 EC2 project and is being extended step by step towards a production-ready setup (see [Status](#status-against-the-practice-brief)).

## Architecture

```mermaid
flowchart TB
    user([Internet users])
    subgraph VPC["VPC 10.0.0.0/16"]
        igw[Internet Gateway]
        subgraph AZ1["Availability Zone 1"]
            pub1["Public subnet 1<br/>ALB node + NAT GW 1"]
            priv1["Private subnet 1<br/>EC2 (nginx)"]
        end
        subgraph AZ2["Availability Zone 2"]
            pub2["Public subnet 2<br/>ALB node + NAT GW 2"]
            priv2["Private subnet 2<br/>EC2 (nginx)"]
        end
        alb{{"Application Load Balancer :80"}}
        asg["Auto Scaling Group<br/>min 2 / max 4, ELB health checks"]
    end
    ssm[(AWS Systems Manager<br/>Session Manager)]
    s3[(S3 bucket<br/>Terraform remote state)]

    user --> igw --> alb
    alb --> priv1
    alb --> priv2
    asg -.manages.-> priv1
    asg -.manages.-> priv2
    priv1 -->|outbound via NAT| pub1
    priv2 -->|outbound via NAT| pub2
    priv1 -.shell access.-> ssm
    priv2 -.shell access.-> ssm
```

### Components

| Component | Details |
|---|---|
| VPC | CIDR from a variable (`10.0.0.0/16` in the example) |
| Subnets | 2 public + 2 private, CIDRs generated with `cidrsubnet()`, AZs chosen with a data source |
| Internet Gateway | Public route table sends `0.0.0.0/0` to the IGW |
| NAT Gateways | One per AZ, each private subnet has its own route table pointing to its local NAT |
| ALB | Internet-facing, HTTP listener on port 80, target group health check on `/` |
| Auto Scaling Group | Launch template, min 2 / max 4 / desired 2, `health_check_type = "ELB"`, 300 s grace period, registered with the target group |
| EC2 | Amazon Linux 2023, Nginx installed through user data, no public IP |
| Access | SSM Session Manager (IAM role with `AmazonSSMManagedInstanceCore`), no SSH, no open ports |
| State | S3 backend with versioning, encryption, public access block and `use_lockfile` locking |

### Security groups

- **ALB SG:** inbound 80 from `0.0.0.0/0`; outbound only TCP 80 to the EC2 security group.
- **EC2 SG:** inbound 80 only from the ALB security group; outbound only TCP 443 (package downloads and SSM).

## Status against the practice brief

### Part 1: production-readiness gaps

| # | Gap | Status | How |
|---|---|---|---|
| 1 | Only works in one region | Partly fixed | Region is a variable and AZs come from `aws_availability_zones`. **Remaining:** `ami_id` is region-specific, so another region needs a different AMI. Plan: use the SSM public parameter for Amazon Linux 2023. |
| 2 | Subnets not tied to VPC range | Fixed | `cidrsubnet(var.vpc_cidr, 8, netnum)` |
| 3 | Copy-paste | Mostly fixed | `for_each` over maps in `locals.tf`. **Remaining:** adding a third AZ still means editing the maps by hand. Plan: drive them from one `az_count` variable. |
| 4 | Nothing replaces a failed server | Fixed | Auto Scaling Group with ELB health checks |
| 5 | Unclear how changes deploy | Not fixed yet | The launch template uses `$Latest`, but there is no `instance_refresh`, so a user data change does **not** replace running servers. Plan: add `instance_refresh` (rolling). |
| 6 | AMI can change without warning | Fixed | AMI is pinned through a variable |
| 7 | Traffic not encrypted | Not done | HTTP only. Plan: ACM certificate, 443 listener, 80 to 443 redirect. |
| 8 | Everything can go out to the internet | Fixed | Egress restricted as above |
| 9 | No way to log in | Fixed | SSM Session Manager |
| 10 | State on laptop | Fixed | S3 backend with locking and versioning (bootstrapped from `backend/`) |
| 11 | No visibility | Not done | Plan: CloudWatch alarm on `HealthyHostCount` with SNS email, ALB access logs |
| 12 | Cost (2 NAT gateways) | Not done | Plan: VPC endpoints (S3 gateway and SSM interface endpoints) to remove NAT |

### Part 2: use cases

| # | Use case | Status |
|---|---|---|
| 1 | Self-healing and scaling | Self-healing done. Scaling policy not yet. |
| 2 | Zero-downtime release and 10% canary | Not done |
| 3 | HTTPS only and `/api` routing | Not done |
| 4 | No internet for servers, no NAT | Not done (SSM currently works through NAT) |
| 5 | Ready for a team | Remote state and locking done. dev/prod environments not yet. |
| 6 | Private PostgreSQL | Not done |
| 7 | Alarms, access logs, rate limiting | Not done |
| 8 | Connect a second VPC | Not done |

### Part 3: console labs

Written answers will be added in `labs/` (status: not started / in progress, update this line).

## Decisions

> Edit this section so it reflects your own reasoning. These are the choices visible in the code.

| Decision | Why | Alternatives considered |
|---|---|---|
| Servers in private subnets | No public IP and no direct inbound path, so only the ALB can reach them | Public subnets (simpler and cheaper, but a larger attack surface) |
| One NAT gateway per AZ | A NAT gateway lives in one AZ, so a shared one would be a cross-AZ dependency and a single point of failure | Single NAT (cheaper, fine for dev), VPC endpoints (no NAT at all, planned) |
| ASG with `health_check_type = "ELB"` | Replaces servers that are running but failing the load balancer check, not only stopped ones | EC2 health checks (miss application failures), fixed instances (no healing) |
| SSM Session Manager instead of SSH | No keys, no open ports, no bastion host, access controlled by IAM | SSH with a bastion host |
| Egress limited to 443 on app servers | Servers only need package downloads and SSM, and ALB only needs to reach the servers | Allow all outbound (simpler, less secure) |
| Pinned AMI | Prevents an unplanned image change from replacing servers on the next apply | `most_recent = true` data source, SSM parameter (planned, for region portability) |
| Remote state bootstrapped from a separate `backend/` folder | A backend bucket cannot be created by the configuration that uses it | Create the bucket manually in the console |
| S3 native locking (`use_lockfile`) | Prevents two people applying at once without needing a DynamoDB table | DynamoDB locking table |

## Things that did not work, and what I learned

> Fill this in honestly. The brief values this as much as the working parts.

- (example) ...what failed...: ...what I learned...

## Project structure

```text
aws-alb-asg-project/
├── backend/
│   └── main.tf                  # one-time bootstrap: S3 bucket for remote state
├── main.tf                      # VPC, subnets, NAT, security groups, ALB, ASG, IAM, S3 backend config
├── locals.tf                    # subnet, NAT and route table maps
├── variables.tf
├── providers.tf
├── user_data.sh                 # installs and starts nginx and SSM agent
├── terraform.tfvars.example
├── .terraform.lock.hcl
└── README.md
```

## Deployment

Prerequisites: AWS account, AWS CLI configured, Terraform 1.10 or newer (needed for `use_lockfile`), Git.

1. Create the state bucket once:

   ```bash
   cd backend
   terraform init
   terraform apply
   cd ..
   ```

2. Copy the example variables and edit them:

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

   Set `ami_id` to an Amazon Linux 2023 AMI **for your region**.

3. Deploy:

   ```bash
   terraform init
   terraform validate
   terraform plan
   terraform apply
   terraform output alb_url
   ```

4. Open the URL. Refresh to see responses from different servers.

### Testing self-healing

Terminate one instance in the EC2 console. The ASG launches a replacement and the ALB target group returns to healthy without running Terraform.

### Connecting to a server

EC2 console, select the instance, Connect, Session Manager. No SSH key is needed.

## Cleanup

NAT gateways, the ALB and EC2 instances are billed by the hour:

```bash
terraform destroy
```

The state bucket in `backend/` is destroyed separately, after the main stack.

## What I learned

- Building a multi-AZ VPC with public and private subnets in Terraform.
- Generating subnets with `cidrsubnet()` and building repeated resources with `for_each`.
- How route tables, the internet gateway and NAT gateways make a subnet public or private.
- Restricting traffic with security groups, including egress rules.
- How an ASG with ELB health checks replaces failed servers.
- Accessing private servers with SSM instead of SSH.
- Remote state, locking and versioning, and why a backend bucket is bootstrapped separately.
