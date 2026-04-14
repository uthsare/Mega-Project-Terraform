# This snippet outputs the ID of the EKS cluster.
/*
  output: This block is used to output the values of the resources that are created by the Terraform configuration.
  cluster_id: This is the ID of the EKS cluster.
  node_group_id: This is the ID of the EKS node group.
  vpc_id: This is the ID of the VPC.
  subnet_ids: This is the list of subnet IDs for the cluster.
*/  

output "cluster_id" {
  value = aws_eks_cluster.uthsare.id
}

output "node_group_id" {
  value = aws_eks_node_group.uthsare.id
}

output "vpc_id" {
  value = aws_vpc.uthsare_vpc.id
}

output "subnet_ids" {
  value = aws_subnet.uthsare_subnet[*].id
}
