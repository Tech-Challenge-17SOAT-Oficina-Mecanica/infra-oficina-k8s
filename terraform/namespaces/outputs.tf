output "namespaces" {
  value = { for ambiente, namespace in kubernetes_namespace_v1.ambiente : ambiente => namespace.metadata[0].name }
}
