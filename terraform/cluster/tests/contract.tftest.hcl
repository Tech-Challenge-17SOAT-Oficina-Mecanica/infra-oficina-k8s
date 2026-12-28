mock_provider "aws" {
  mock_data "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/existing-lab-role" }
  }
}

variables {
  vpc_id            = "vpc-test"
  cluster_role_name = "test-cluster-role"
  node_role_name    = "test-node-role"
  subnet_ids        = ["subnet-a", "subnet-b"]
  admin_cidrs       = ["203.0.113.10/32"]
}

override_data {
  target = data.aws_subnet.selected["subnet-a"]
  values = {
    vpc_id                  = "vpc-test"
    availability_zone       = "us-east-1a"
    map_public_ip_on_launch = true
  }
}
override_data {
  target = data.aws_subnet.selected["subnet-b"]
  values = {
    vpc_id                  = "vpc-test"
    availability_zone       = "us-east-1b"
    map_public_ip_on_launch = true
  }
}

run "academic_cluster" {
  command = plan
  assert {
    condition     = aws_eks_node_group.oficina.scaling_config[0].max_size == 2 && aws_eks_node_group.oficina.scaling_config[0].desired_size == 2
    error_message = "O laboratorio deve usar no maximo duas maquinas."
  }
  assert {
    condition     = aws_eks_cluster.oficina.vpc_config[0].endpoint_private_access
    error_message = "Os nos devem acessar o endpoint privado."
  }
}

run "reject_public_endpoint_for_everyone" {
  command = plan
  variables { admin_cidrs = ["0.0.0.0/0"] }
  expect_failures = [var.admin_cidrs]
}

run "private_endpoint_without_administrator" {
  command = plan
  variables { admin_cidrs = [] }
  assert {
    condition     = !aws_eks_cluster.oficina.vpc_config[0].endpoint_public_access && aws_eks_cluster.oficina.vpc_config[0].endpoint_private_access
    error_message = "Sem IP administrativo, somente o endpoint privado deve permanecer habilitado."
  }
}

run "reject_single_subnet" {
  command = plan
  variables { subnet_ids = ["subnet-a"] }
  expect_failures = [var.subnet_ids]
}

run "reject_more_than_two_nodes" {
  command = plan
  variables { node_count = 3 }
  expect_failures = [var.node_count]
}
