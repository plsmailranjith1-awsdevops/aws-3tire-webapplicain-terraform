# AWS 3-Tier Web Application Deployment & Infrastructure Automation

Real deployable portfolio project: Internet -> ALB -> EC2 Auto Scaling -> RDS PostgreSQL.

Terraform provisions a VPC across two Availability Zones, public/private subnets, NAT, ALB, EC2 Auto Scaling, IAM, security groups and RDS.

## Deploy
1. Install AWS CLI and Terraform.
2. Configure AWS CLI locally.
3. Copy `terraform/terraform.tfvars.example` to `terraform/terraform.tfvars` and set a strong DB password.
4. Run:
   `cd terraform`
   `terraform init`
   `terraform fmt -recursive`
   `terraform validate`
   `terraform plan`
   `terraform apply`
5. Open the `application_url` Terraform output.
6. Test `/health`.

## Destroy
`terraform destroy`

AWS resources can cost money. Destroy the stack when finished. Never commit credentials, private keys or terraform.tfvars.
