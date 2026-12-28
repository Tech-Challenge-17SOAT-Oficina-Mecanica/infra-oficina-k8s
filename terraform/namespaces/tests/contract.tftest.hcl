mock_provider "kubernetes" {}

run "dois_ambientes_isolados" {
  command = plan
  assert {
    condition     = output.namespaces == { homologacao = "oficina-homologacao", producao = "oficina-producao" }
    error_message = "Os namespaces devem seguir a ADR-004."
  }
  assert {
    condition     = kubernetes_resource_quota_v1.homologacao.metadata[0].namespace == "oficina-homologacao"
    error_message = "O limite de recursos deve valer para homologacao."
  }
}
