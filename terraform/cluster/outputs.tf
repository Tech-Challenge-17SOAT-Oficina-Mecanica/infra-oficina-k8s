output "cluster_name" { value = aws_eks_cluster.oficina.name }
output "ecr_repository_url" { value = aws_ecr_repository.api.repository_url }
output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region us-east-1 --name ${aws_eks_cluster.oficina.name} --alias oficina-aws"
}
