# Curso prático de Red Hat Connectivity Link — OpenBank

Uma apostila para aprender conectividade e gestão de APIs no OpenShift, acompanhando a evolução do banco fictício OpenBank: da implantação dos serviços à publicação de APIs com acesso controlado para parceiros.

## Objetivos

Ao concluir o percurso, você deverá conseguir separar responsabilidades de plataforma e aplicação, configurar Gateway e HTTPRoutes, publicar APIs por HTTPS, testar alterações de tráfego e operar o ciclo de solicitação, aprovação e revogação de API keys.

## Percurso

| Módulo | O que você construirá |
| --- | --- |
| [00 — Preparação](modulos/00-preparacao/README.md) | Ambiente, namespaces, imagem e oito APIs de laboratório |
| [01 — Fundamentos](modulos/01-fundamentos/README.md) | Modelo de arquitetura, responsabilidades e permissões |
| [02 — Gateway](modulos/02-gateway/README.md) | Gateway compartilhado e primeira HTTPRoute |
| [03 — Exposição](modulos/03-exposicao/README.md) | Entrada HTTPS, APIs adicionais e validação de isolamento |
| [04 — Tráfego](modulos/04-trafego/README.md) | Métodos HTTP, headers, rewrite, roteamento por versão e canário |
| [05 — Gestão de APIs](modulos/05-api-management/README.md) | Catálogo, autenticação, planos, aprovação e revogação |

Siga a ordem. Os módulos compartilham o mesmo cluster e não removem os recursos necessários à etapa seguinte. O módulo 01 organiza os conceitos e permissões encontrados nos registros de preparação e exposição; não existe um arquivo histórico `outputs/modulo-01-*`.

## Cenário e arquitetura

A equipe Core Banking oferece customers, accounts e payments. A equipe de parceiros oferece exchange e premium. Fraud fica acessível internamente para a API de pagamentos. Legacy simula um sistema legado; unstable permite investigar erros e latência.

```mermaid
flowchart TD
  C["Consumidor da API"] --> R["Route OpenShift: HTTPS"]
  R --> G["Gateway: listener HTTP"]
  G --> H["HTTPRoutes por equipe"]
  H --> B["Serviços OpenBank"]
  G --> A["Authorino: autenticação"]
  G --> L["Limitador: limites de consumo"]
  P["Políticas RHCL"] -.-> G
```

A Route termina TLS na borda e encaminha HTTP ao Gateway. Esse desenho não configura TLS entre todos os componentes. Os serviços são simulações com dados fictícios.

| Namespace | Papel |
| --- | --- |
| `kuadrant-system` | Operadores e componentes RHCL |
| `openbank-gateway` | Gateway e exposição externa |
| `openbank-core` | APIs do banco e políticas da API customers |
| `openbank-partners` | APIs de parceiros e pod cliente |
| `openbank-mcp` | Reservado no laboratório; sem exercício MCP neste repositório |
| `openbank-observability` | Reservado; sem instalação de uma stack de observabilidade neste curso |

## Ambiente de referência

Os registros em `outputs/` mostram OpenShift **4.20.46** e RHCL **1.5.0**, com GatewayClass `openshift-default`. São evidências de uma execução anterior, não uma certificação de compatibilidade para outros ambientes. As APIs de extensão usam versões alpha; confira os schemas instalados com `oc explain`.

Você precisará de `git`, Bash, `oc`, `curl`, `jq`, acesso ao console e de um cluster de laboratório com RHCL 1.5, Gateway API e registry interno disponíveis. A preparação de infraestrutura e o provisionamento do cluster são pré-requisitos; o módulo 00 explica a conferência e a instalação do operador pelo console.

## Como executar

```bash
git clone https://github.com/raphaelmorsch/curso-rhcl.git
cd curso-rhcl/openbank-lab
oc whoami
export LAB_DIR="$PWD"
export GATEWAY_NS=openbank-gateway
export GATEWAY_NAME=openbank-gateway
export GATEWAY_CLASS=openshift-default
export APPS_DOMAIN=$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')
export GATEWAY_HOST="api-openbank.${APPS_DOMAIN}"
export BASE_URL="https://${GATEWAY_HOST}"
```

Todos os blocos de comandos dos módulos partem de `curso-rhcl/openbank-lab`. Em uma nova sessão, refaça as variáveis. As alterações são executadas por administrador, exceto quando o texto indica o usuário proprietário ou consumidor.

Os manifests e `deploy-routes.sh` guardam o domínio da execução original. Antes de aplicar qualquer um deles, siga a adaptação descrita no módulo 00. Não aplique todo o diretório `manifests/` de uma vez: os experimentos substituem a mesma HTTPRoute e as políticas mudam o comportamento dos testes anteriores.

## Organização do repositório

- `modulos/`: apostila e navegação sequencial.
- `openbank-lab/applications/`: aplicação FastAPI e construção da imagem.
- `openbank-lab/manifests/`: recursos usados em cada exercício.
- `openbank-lab/scripts/`: implantação e validação das APIs.
- `outputs/`: registros históricos; podem conter tentativas, erros e configurações intermediárias. Use os procedimentos da apostila como sequência de execução.

## Critério de conclusão

Registre resultados, condições dos recursos e códigos HTTP. Um `oc apply` bem-sucedido confirma a aceitação pelo servidor da API; não prova que o tráfego já está funcionando. Compare `observedGeneration` com a geração atual quando houver alterações.

Esta edição cobre integralmente o percurso disponível no repositório, dos módulos 00 a 05. Não apresenta MCP, OIDC, DNS multicluster ou uma stack de métricas como laboratórios concluídos, pois esses exercícios não estão presentes nas fontes.

## Referências

- [Documentação Red Hat Connectivity Link](https://docs.redhat.com/en/documentation/red_hat_connectivity_link/)
- [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/)
- [Código das APIs](openbank-lab/applications/openbank-api/main.py)

Para features e suporte de RHCL 1.5, selecione a documentação dessa versão. Os schemas e resultados preservados no repositório são a referência operacional desta apostila.

**Comece pelo [módulo 00](modulos/00-preparacao/README.md).**
