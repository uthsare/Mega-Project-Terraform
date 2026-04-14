provider "aws" {
  region = "eu-north-1"
}

resource "aws_vpc" "uthsare_vpc" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "uthsare-vpc"
  }
}

resource "aws_subnet" "uthsare_subnet" {
  count = 2
  vpc_id                  = aws_vpc.uthsare_vpc.id
  cidr_block              = cidrsubnet(aws_vpc.uthsare_vpc.cidr_block, 8, count.index)
  availability_zone       = element(["eu-north-1a", "eu-north-1b"], count.index)
  map_public_ip_on_launch = true

  tags = {
    Name = "uthsare-subnet-${count.index}"
  }
}

# This snippet creates the Internet Gateway (IGW).
/*
  Connecting to the World: By default, a VPC is totally isolated. It has no connection to the public internet. This aws_internet_gateway resource creates a gateway that allows traffic to flow into and out of your VPC.
  vpc_id = aws_vpc.uthsare_vpc.id: This line "attaches" the gateway to your specific VPC. It’s like plugging an ethernet cable from your building's router into the ISP's wall jack.
  Why you need it for EKS: Since you are running a Kubernetes cluster, your worker nodes need to download container images (from ECR or Docker Hub) and communicate with the AWS EKS control plane. This gateway makes that communication possible.
*/
resource "aws_internet_gateway" "uthsare_igw" {
  vpc_id = aws_vpc.uthsare_vpc.id

  tags = {
    Name = "uthsare-igw"
  }
}

# This snippet creates the Route Table.
/*
  aws_route_table: This resource defines a set of rules (called routes) that determine where network traffic from your subnets is directed.
  route Block:
    cidr_block = "0.0.0.0/0": In networking terms, 0.0.0.0/0 means "The entire Internet."
    gateway_id: This tells the network: "If a data packet is trying to go to any address on the internet, send it through the Internet Gateway."
*/
resource "aws_route_table" "uthsare_route_table" {
  vpc_id = aws_vpc.uthsare_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.uthsare_igw.id
  }

  tags = {
    Name = "uthsare-route-table"
  }
}

# This snippet associates the Route Table with the Subnets.
/*
  aws_route_table_association: This resource links a route table to a subnet. Without this link, the route table rules don't apply to the subnet's traffic.
  count = 2: This tells Terraform to create two associations, one for each subnet defined in aws_subnet.uthsare_subnet.
  subnet_id: This points to the specific subnet we want to attach the route table to.
  route_table_id: This points to the route table we just created.
*/
resource "aws_route_table_association" "uthsare_association" {
  count          = 2
  subnet_id      = aws_subnet.uthsare_subnet[count.index].id
  route_table_id = aws_route_table.uthsare_route_table.id
}

# This snippet creates the Security Group for the EKS Cluster.
/*
  aws_security_group: This resource creates a virtual firewall for your cluster. It controls the inbound and outbound traffic to your EKS control plane.
  vpc_id: This links the security group to your VPC.
  egress Block:
    from_port = 0: This means "start from port 0".
    to_port = 0: This means "go up to port 0".
    protocol = "-1": This means "all protocols" (TCP, UDP, ICMP, etc.).
    cidr_blocks = ["0.0.0.0/0"]: This means "allow traffic to/from any IP address on the internet."
*/
resource "aws_security_group" "uthsare_cluster_sg" {
  vpc_id = aws_vpc.uthsare_vpc.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "uthsare-cluster-sg"
  }
}

# This snippet creates the Security Group for the EKS Worker Nodes.
/*
  aws_security_group: This resource creates a virtual firewall for your worker nodes. It controls the inbound and outbound traffic to your EKS worker nodes.
  vpc_id: This links the security group to your VPC.
  ingress Block:
    from_port = 0: This means "start from port 0".
    to_port = 0: This means "go up to port 0".
    protocol = "-1": This means "all protocols" (TCP, UDP, ICMP, etc.).
    cidr_blocks = ["0.0.0.0/0"]: This means "allow traffic to/from any IP address on the internet."
  egress Block:
    from_port = 0: This means "start from port 0".
    to_port = 0: This means "go up to port 0".
    protocol = "-1": This means "all protocols" (TCP, UDP, ICMP, etc.).
    cidr_blocks = ["0.0.0.0/0"]: This means "allow traffic to/from any IP address on the internet."
*/
resource "aws_security_group" "uthsare_node_sg" {
  vpc_id = aws_vpc.uthsare_vpc.id

  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "uthsare-node-sg"
  }
}

# This snippet creates the EKS Cluster.
/*
  aws_eks_cluster: This resource creates an Amazon EKS cluster.
  name: This is the name of the cluster.
  role_arn: This is the ARN of the IAM role that will be used for the cluster.
  vpc_config: This is the configuration for the VPC.
  subnet_ids: This is the list of subnet IDs for the cluster.
  security_group_ids: This is the list of security group IDs for the cluster.
*/
resource "aws_eks_cluster" "uthsare" {
  name     = "uthsare-cluster"
  role_arn = aws_iam_role.uthsare_cluster_role.arn

  vpc_config {
    subnet_ids         = aws_subnet.uthsare_subnet[*].id
    security_group_ids = [aws_security_group.uthsare_cluster_sg.id]
  }
}

# This snippet creates the EKS Addon.
/*
  aws_eks_addon: This resource creates an EKS addon.
  cluster_name: This is the name of the cluster.
  addon_name: This is the name of the addon.
  resolve_conflicts_on_create: This is the name of the addon.
  resolve_conflicts_on_update: This is the name of the addon.
*/
resource "aws_eks_addon" "ebs_csi_driver" {
  cluster_name    = aws_eks_cluster.uthsare.name
  addon_name      = "aws-ebs-csi-driver"
  
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

# This snippet creates the EKS Node Group.
/*
  aws_eks_node_group: This resource creates an EKS node group.
  cluster_name: This is the name of the cluster.
  node_group_name: This is the name of the node group.
  node_role_arn: This is the ARN of the IAM role that will be used for the node group.
  subnet_ids: This is the list of subnet IDs for the node group.
  scaling_config: This is the configuration for the scaling of the node group.
  instance_types: This is the list of instance types for the node group.
  remote_access: This is the configuration for the remote access to the node group.
*/
resource "aws_eks_node_group" "uthsare" {
  cluster_name    = aws_eks_cluster.uthsare.name
  node_group_name = "uthsare-node-group"
  node_role_arn   = aws_iam_role.uthsare_node_group_role.arn
  subnet_ids      = aws_subnet.uthsare_subnet[*].id

  scaling_config {
    desired_size = 3
    max_size     = 3
    min_size     = 3
  }

  instance_types = ["t2.medium"]

  remote_access {
    ec2_ssh_key = var.ssh_key_name
    source_security_group_ids = [aws_security_group.uthsare_node_sg.id]
  }
}

# This snippet creates the IAM Role for the EKS Cluster.
/*
  aws_iam_role: This resource creates an IAM role.
  name: This is the name of the role.
  assume_role_policy: This is the policy that will be used for the role.
*/
resource "aws_iam_role" "uthsare_cluster_role" {
  name = "uthsare-cluster-role"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "eks.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

# This snippet creates the IAM Role Policy Attachment for the EKS Cluster.
/*
  aws_iam_role_policy_attachment: This resource creates an IAM role policy attachment.
  role: This is the name of the role.
  policy_arn: This is the ARN of the policy that will be used for the role.
*/
resource "aws_iam_role_policy_attachment" "uthsare_cluster_role_policy" {
  role       = aws_iam_role.uthsare_cluster_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# This snippet creates the IAM Role for the EKS Node Group.
/*
  aws_iam_role: This resource creates an IAM role.
  name: This is the name of the role.
  assume_role_policy: This is the policy that will be used for the role.
*/
resource "aws_iam_role" "uthsare_node_group_role" {
  name = "uthsare-node-group-role"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "ec2.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

# This snippet creates the IAM Role Policy Attachment for the EKS Node Group.
/*
  aws_iam_role_policy_attachment: This resource creates an IAM role policy attachment.
  role: This is the name of the role.
  policy_arn: This is the ARN of the policy that will be used for the role.
*/
resource "aws_iam_role_policy_attachment" "uthsare_node_group_role_policy" {
  role       = aws_iam_role.uthsare_node_group_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

# This snippet creates the IAM Role Policy Attachment for the EKS Node Group.
/*
  aws_iam_role_policy_attachment: This resource creates an IAM role policy attachment.
  role: This is the name of the role.
  policy_arn: This is the ARN of the policy that will be used for the role.
*/
resource "aws_iam_role_policy_attachment" "uthsare_node_group_cni_policy" {
  role       = aws_iam_role.uthsare_node_group_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

# This snippet creates the IAM Role Policy Attachment for the EKS Node Group.
/*
  aws_iam_role_policy_attachment: This resource creates an IAM role policy attachment.
  role: This is the name of the role.
  policy_arn: This is the ARN of the policy that will be used for the role.
*/
resource "aws_iam_role_policy_attachment" "uthsare_node_group_registry_policy" {
  role       = aws_iam_role.uthsare_node_group_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# This snippet creates the IAM Role Policy Attachment for the EKS Node Group.
/*
  aws_iam_role_policy_attachment: This resource creates an IAM role policy attachment.
  role: This is the name of the role.
  policy_arn: This is the ARN of the policy that will be used for the role.
*/
resource "aws_iam_role_policy_attachment" "uthsare_node_group_ebs_policy" {
  role       = aws_iam_role.uthsare_node_group_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}
  