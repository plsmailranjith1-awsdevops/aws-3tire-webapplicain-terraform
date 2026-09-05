data "aws_availability_zones" "a"{state="available"} data "aws_ami" "al2023"{most_recent=true,owners=["amazon"] filter{name="name" values=["al2023-ami-2023*-x86_64"]}}
locals{azs=slice(data.aws_availability_zones.a.names,0,2)}
resource "aws_vpc" "v"{cidr_block=var.vpc_cidr,enable_dns_support=true,enable_dns_hostnames=true,tags={Name="${var.project_name}-vpc"}}
resource "aws_internet_gateway" "igw"{vpc_id=aws_vpc.v.id}
resource "aws_subnet" "public"{count=2,vpc_id=aws_vpc.v.id,availability_zone=local.azs[count.index],cidr_block=cidrsubnet(var.vpc_cidr,8,count.index),map_public_ip_on_launch=true,tags={Tier="public"}}
resource "aws_subnet" "app"{count=2,vpc_id=aws_vpc.v.id,availability_zone=local.azs[count.index],cidr_block=cidrsubnet(var.vpc_cidr,8,count.index+10),tags={Tier="app"}}
resource "aws_subnet" "db"{count=2,vpc_id=aws_vpc.v.id,availability_zone=local.azs[count.index],cidr_block=cidrsubnet(var.vpc_cidr,8,count.index+20),tags={Tier="db"}}
resource "aws_eip" "nat"{domain="vpc"} resource "aws_nat_gateway" "nat"{allocation_id=aws_eip.nat.id,subnet_id=aws_subnet.public[0].id,depends_on=[aws_internet_gateway.igw]}
resource "aws_route_table" "pub"{vpc_id=aws_vpc.v.id,route{cidr_block="0.0.0.0/0",gateway_id=aws_internet_gateway.igw.id}}
resource "aws_route_table_association" "pub"{count=2,route_table_id=aws_route_table.pub.id,subnet_id=aws_subnet.public[count.index].id}
resource "aws_route_table" "priv"{vpc_id=aws_vpc.v.id,route{cidr_block="0.0.0.0/0",nat_gateway_id=aws_nat_gateway.nat.id}}
resource "aws_route_table_association" "app"{count=2,route_table_id=aws_route_table.priv.id,subnet_id=aws_subnet.app[count.index].id}
resource "aws_route_table_association" "db"{count=2,route_table_id=aws_route_table.priv.id,subnet_id=aws_subnet.db[count.index].id}

resource "aws_security_group" "alb"{name="${var.project_name}-alb",vpc_id=aws_vpc.v.id,ingress{from_port=80,to_port=80,protocol="tcp",cidr_blocks=["0.0.0.0/0"]},egress{from_port=0,to_port=0,protocol="-1",cidr_blocks=["0.0.0.0/0"]}}
resource "aws_security_group" "app"{name="${var.project_name}-app",vpc_id=aws_vpc.v.id,ingress{from_port=3000,to_port=3000,protocol="tcp",security_groups=[aws_security_group.alb.id]},egress{from_port=0,to_port=0,protocol="-1",cidr_blocks=["0.0.0.0/0"]}}
resource "aws_security_group" "db"{name="${var.project_name}-db",vpc_id=aws_vpc.v.id,ingress{from_port=5432,to_port=5432,protocol="tcp",security_groups=[aws_security_group.app.id]},egress{from_port=0,to_port=0,protocol="-1",cidr_blocks=["0.0.0.0/0"]}}

resource "aws_iam_role" "ec2"{name="${var.project_name}-ec2",assume_role_policy=jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="ec2.amazonaws.com"},Action="sts:AssumeRole"}]})}
resource "aws_iam_role_policy_attachment" "ssm"{role=aws_iam_role.ec2.name,policy_arn="arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"}
resource "aws_iam_instance_profile" "ec2"{name="${var.project_name}-profile",role=aws_iam_role.ec2.name}

resource "aws_lb" "alb"{name=substr("${var.project_name}-alb",0,32),load_balancer_type="application",subnets=aws_subnet.public[*].id,security_groups=[aws_security_group.alb.id]}
resource "aws_lb_target_group" "tg"{name=substr("${var.project_name}-tg",0,32),port=3000,protocol="HTTP",vpc_id=aws_vpc.v.id,target_type="instance",health_check{path="/health"}}
resource "aws_lb_listener" "http"{load_balancer_arn=aws_lb.alb.arn,port=80,protocol="HTTP",default_action{type="forward",target_group_arn=aws_lb_target_group.tg.arn}}

resource "aws_launch_template" "app"{name_prefix="${var.project_name}-",image_id=data.aws_ami.al2023.id,instance_type=var.instance_type,vpc_security_group_ids=[aws_security_group.app.id],iam_instance_profile{name=aws_iam_instance_profile.ec2.name},user_data=base64encode(templatefile("${path.module}/user-data.sh",{db_host=aws_db_instance.db.address,db_name=var.db_name,db_user=var.db_username,db_password=var.db_password,package=file("${path.module}/../app/package.json"),server=file("${path.module}/../app/server.js")}))}
resource "aws_autoscaling_group" "app"{min_size=2,max_size=4,desired_capacity=2,vpc_zone_identifier=aws_subnet.app[*].id,target_group_arns=[aws_lb_target_group.tg.arn],health_check_type="ELB",launch_template{id=aws_launch_template.app.id,version="$Latest"}}

resource "aws_db_subnet_group" "db"{name="${var.project_name}-db",subnet_ids=aws_subnet.db[*].id}
resource "aws_db_instance" "db"{identifier="${var.project_name}-postgres",engine="postgres",engine_version="16",instance_class=var.db_instance_class,allocated_storage=20,storage_type="gp3",db_name=var.db_name,username=var.db_username,password=var.db_password,db_subnet_group_name=aws_db_subnet_group.db.name,vpc_security_group_ids=[aws_security_group.db.id],publicly_accessible=false,skip_final_snapshot=true}
