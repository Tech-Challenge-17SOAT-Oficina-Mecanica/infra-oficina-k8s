# infra-oficina-k8s

Infraestrutura Kubernetes da oficina mecânica na AWS, com Terraform. Este repositório cria o **cluster**; a API que
roda nele fica em [`pos-fiap-oficina-mecanica`](https://github.com/Tech-Challenge-17SOAT-Oficina-Mecanica/pos-fiap-oficina-mecanica).

## O que é criado

| Módulo | Recursos |
| --- | --- |
| `terraform/state` | Proteções do bucket S3 que guarda os estados do Terraform dos repositórios de infraestrutura |
| `terraform/cluster` | EKS, grupo de até dois nós `t3.medium`, ECR e Metrics Server |
| `terraform/namespaces` | `oficina-homologacao` e `oficina-producao`, com limite de recursos em homologação |

A VPC, as sub-redes e as funções IAM já existem no AWS Academy e são descobertas pela pipeline.

```mermaid
flowchart LR
    GH[GitHub Actions] -->|Terraform| EKS
    GH -->|estado| S3[(Bucket S3)]
    subgraph AWS["AWS · us-east-1"]
        S3
        ECR[ECR]
        subgraph EKS["Amazon EKS · até 2 nós"]
            H[oficina-homologacao]
            P[oficina-producao]
        end
        ECR -->|imagens| EKS
    end
```

## Ordem de execução entre os repositórios

1. **`infra-oficina-k8s`**: cluster, ECR e namespaces.
2. `infra-oficina-db`: banco, que só aceita conexões da rede do cluster.
3. `pos-fiap-oficina-mecanica`: configuração, migrations e API.
4. `app-lambda-oficina-auth`: autenticação por CPF.

A remoção segue a ordem inversa. Execute **um repositório por vez**: os deploys liberam o acesso ao cluster
temporariamente e não devem se sobrepor.

## CI/CD

| Evento | O que acontece |
| --- | --- |
| Pull request | Valida workflows, scripts e Terraform, sem acessar a AWS |
| Merge na `homolog` | Mostra o plano do Terraform, sem alterar recursos |
| Merge na `main` | Aplica o Terraform |

O cluster é único para os dois ambientes, por isso só a `main` aplica mudanças. O workflow de infraestrutura espera a
validação do mesmo commit e bloqueia planos que removem ou substituem recursos.

## Configuração

Em **Settings → Secrets and variables → Actions**, de preferência na organização:

| Tipo | Nome | Valor |
| --- | --- | --- |
| Variable | `AWS_ACCOUNT_ID` | ID de 12 dígitos da conta |
| Variable | `DEPLOY_ENABLED` | `true` para permitir o acesso à AWS. Sem ela, só as validações rodam |
| Variable | `ADMIN_CIDR` | Opcional: seu IPv4 com `/32`, para usar `kubectl` no seu computador |
| Secret | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Sessão do AWS Academy, renovada a cada uso |

Depois de configurar, execute **2 · Infraestrutura Kubernetes → Run workflow** na `main`.

> O cluster, os nós e o banco consomem créditos enquanto existirem, mesmo sem uso.

## Ambiente antigo

O cluster criado pelo repositório principal tem o mesmo nome e outro estado. A pipeline **não** o adota nem o apaga: ela
para com uma mensagem. É preciso removê-lo antes, com o código e o estado de origem.

## Testes locais

```bash
bash scripts/test-prepare-aws-state.sh
bash scripts/test-provision.sh
```

Usam AWS e Terraform simulados. Não comprovam permissões do Academy: isso só é verificado no primeiro `apply`.
