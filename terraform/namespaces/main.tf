# Um namespace por ambiente, no mesmo cluster (ADR-004).
# Secret e ConfigMap da API nao ficam aqui: dependem do endereco do banco e sao
# criados pelo deploy do repositorio pos-fiap-oficina-mecanica.
resource "kubernetes_namespace_v1" "ambiente" {
  for_each = toset(["homologacao", "producao"])
  metadata {
    name   = "oficina-${each.key}"
    labels = { ambiente = each.key }
  }
}

# Limita homologacao para que um teste nao consuma as maquinas usadas por producao.
# Comporta dois pods da API, o pod extra do rolling update e um Job de migrations.
resource "kubernetes_resource_quota_v1" "homologacao" {
  metadata {
    name      = "limite-do-ambiente"
    namespace = kubernetes_namespace_v1.ambiente["homologacao"].metadata[0].name
  }
  spec {
    hard = {
      "requests.cpu"    = "600m"
      "requests.memory" = "1Gi"
      "limits.cpu"      = "3"
      "limits.memory"   = "2Gi"
      "pods"            = "8"
    }
  }
}

# A quota exige recursos declarados; estes valores valem para quem nao os informar.
resource "kubernetes_limit_range_v1" "homologacao" {
  metadata {
    name      = "recursos-padrao"
    namespace = kubernetes_namespace_v1.ambiente["homologacao"].metadata[0].name
  }
  spec {
    limit {
      type = "Container"
      default_request = {
        cpu    = "50m"
        memory = "64Mi"
      }
      default = {
        cpu    = "250m"
        memory = "128Mi"
      }
    }
  }
}
