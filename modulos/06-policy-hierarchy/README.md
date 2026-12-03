# Module 06 — Gateway Governance and Policy Hierarchy

## 1. Objetivos

Demonstrar como o Red Hat Connectivity Link permite estabelecer governança centralizada de conectividade e consumo de APIs, preservando a autonomia dos times de desenvolvimento.

### Learning Objectives

- Compreender a hierarquia de políticas.
- Diferenciar políticas padrão de políticas mandatórias.
- Compreender Atomic e Merge strategies.
- Implementar guardrails corporativos.
- Validar a composição de políticas no Limitador.
- Investigar problemas de associação de HTTPRoutes.
- Diagnosticar falhas de encaminhamento no Envoy.

## 2. Ambiente

| Componente | Configuração |
|---|---|
| OpenShift | 4.20 |
| Connectivity Link | 1.5.0 |
| GatewayClass | openshift-default |
| Gateway Controller | openshift.io/gateway-controller/v1 |
| Gateway Namespace | openbank-gateway |
| Application Namespace | openbank-core |
| Consumer Namespace | openbank-partners |
| Rate Limiting Engine | Limitador |
| Período de execução | 02–03 de dezembro de 2026 (UTC) |

## 3. Fundamentos de Gateway Governance

Em uma arquitetura compartilhada de APIs, existem diferentes níveis de responsabilidade.

### Platform Engineering Team

Responsável por:

- Administração dos Gateways.
- Políticas corporativas.
- Controles mandatórios.
- Proteção da infraestrutura compartilhada.
- Delegação de responsabilidades.

### Application Development Team

Responsável por:

- HTTPRoutes.
- Serviços e aplicações.
- Políticas específicas das APIs.
- Requisitos particulares de consumo.

### Policy Hierarchy

```mermaid
flowchart TD
    P[Platform Engineering Team]
    G[Gateway]
    L[Gateway Listener]

    P --> G
    G --> L

    L --> R1[Core Banking HTTPRoute]
    L --> R2[Partners HTTPRoute]

    R1 --> A1[Application Policies]
    R2 --> A2[Application Policies]
```

A hierarquia permite estabelecer políticas em níveis mais abrangentes e níveis mais específicos.

## 4. Policy Strategies

### Defaults

Políticas padrão aplicadas quando não existem políticas mais específicas, ou compostas com elas de acordo com a estratégia utilizada.

### Overrides

Políticas superiores com precedência sobre políticas mais específicas.

### Atomic

A composição considera o conjunto de regras da política como uma unidade.

### Merge

As regras são combinadas, permitindo a preservação de regras não conflitantes.

| Estratégia | Comportamento conceitual |
|---|---|
| Atomic Defaults | Política mais específica substitui a política padrão |
| Atomic Overrides | Política superior substitui a política mais específica |
| Merged Defaults | Combinação com precedência das regras mais específicas em conflitos |
| Merged Overrides | Combinação com precedência das regras superiores em conflitos |

Neste laboratório, validamos funcionalmente Atomic Defaults e Merged Overrides.

## 5. LAB 06.01 — Corporate Guardrails

### Objetivo

Demonstrar que o administrador da plataforma pode estabelecer um limite corporativo mandatório, mesmo quando o desenvolvedor configura um limite diferente para sua API.

### Cenário

| Regra | Origem | Limite |
|---|---|---|
| corporate-limit | Gateway Policy | 5 req/min |
| corporate-limit | Developer Policy | 15 req/min |
| application-protection | Developer Policy | 100 req/min |

O conflito de nomes entre as regras corporate-limit foi proposital.

### Arquitetura

```mermaid
flowchart TD
    P[Platform Administrator]
    D[Application Developer]
    C[OpenBank Client]

    P --> CP[Corporate RateLimitPolicy]
    D --> DP[Developer RateLimitPolicy]

    CP --> G[Governance Gateway]
    DP --> R[Legacy Governance HTTPRoute]

    C --> G
    G --> R
    R --> S[Existing Legacy API Service]

    CP --> K[Kuadrant Operator]
    DP --> K

    K --> L[Limitador]
    G <-->|Rate Limit Checks| L
```

Criamos um Gateway independente para evitar interferência nas políticas e API Products construídos durante o Módulo 05.

## 6. Gateway Experimental

Arquivo:

`manifests/governance/gateway.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: openbank-governance
  namespace: openbank-gateway
  labels:
    kuadrant.io/gateway: "true"
spec:
  gatewayClassName: openshift-default
  listeners:
    - name: http
      hostname: governance.openbank.test
      port: 80
      protocol: HTTP
      allowedRoutes:
        namespaces:
          from: Selector
          selector:
            matchLabels:
              openbank.io/gateway-access: enabled
```

Aplicação:

```bash
oc apply -f manifests/governance/gateway.yaml

oc wait gateway/openbank-governance \
  -n openbank-gateway \
  --for=condition=Programmed \
  --timeout=120s
```

### Decisão arquitetural

Utilizamos o hostname `governance.openbank.test` exclusivamente para o laboratório.

Não foi necessário criar uma OpenShift Route ou configurar DNS externo.

O acesso foi realizado diretamente pelo Service interno do Gateway, informando o header Host correspondente ao listener.

## 7. HTTPRoute Experimental

Arquivo:

`manifests/governance/route.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: legacy-governance
  namespace: openbank-core
  labels:
    app: legacy-api
    app.kubernetes.io/part-of: openbank
spec:
  parentRefs:
    - name: openbank-governance
      namespace: openbank-gateway
      sectionName: http
  hostnames:
    - governance.openbank.test
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /legacy
      backendRefs:
        - name: legacy-api
          port: 8080
```

```bash
oc apply --dry-run=server --validate=strict \
  -f manifests/governance/route.yaml

oc apply -f manifests/governance/route.yaml
```

Validação:

```bash
oc get httproute legacy-governance \
  -n openbank-core -o json \
  | jq '.status.parents'
```

Resultado observado após as correções:

```text
Accepted=True
ResolvedRefs=True
```

## 8. Conectividade interna

```bash
GOV_SVC=openbank-governance-openshift-default

GOV_URL="http://${GOV_SVC}.openbank-gateway.svc.cluster.local"
```

```bash
oc exec -n openbank-partners openbank-client -- \
  curl -sS -i \
  -H 'Host: governance.openbank.test' \
  "${GOV_URL}/legacy"
```

Resultado obtido:

```http
HTTP/1.1 200 OK
server: uvicorn
content-type: application/json
x-api-version: 1.0.0
x-backend: legacy-api-58d94cfbfb-29kln
```

```json
{
  "system": "OpenBank Mainframe Simulator",
  "protocol": "HTTP",
  "version": "1.0.0",
  "request_path": "/legacy",
  "channel": "unknown"
}
```

### Aprendizado

O endereço DNS utilizado para estabelecer a conexão TCP não precisa ser o mesmo hostname utilizado para o roteamento HTTP.

O header Host permite selecionar a HTTPRoute correspondente.

Também observamos que as manipulações de headers configuradas na HTTPRoute original não foram herdadas pela nova HTTPRoute, apesar de ambas utilizarem o mesmo backend.

## 9. Corporate RateLimitPolicy — Atomic Defaults

Arquivo:

`manifests/governance/corporate-policy.yaml`

```yaml
apiVersion: kuadrant.io/v1
kind: RateLimitPolicy
metadata:
  name: corporate-governance
  namespace: openbank-gateway
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: openbank-governance
  defaults:
    strategy: atomic
    limits:
      corporate-limit:
        rates:
          - limit: 5
            window: 1m
```

```bash
oc apply -f manifests/governance/corporate-policy.yaml
```

## 10. Developer RateLimitPolicy

Arquivo:

`manifests/governance/developer-policy.yaml`

```yaml
apiVersion: kuadrant.io/v1
kind: RateLimitPolicy
metadata:
  name: legacy-developer
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: legacy-governance
  limits:
    corporate-limit:
      rates:
        - limit: 15
          window: 1m
    application-protection:
      rates:
        - limit: 100
          window: 1m
```

```bash
oc apply -f manifests/governance/developer-policy.yaml
```

## 11. Test Function

```bash
test_governance() {
  local REQUESTS="$1"

  oc exec -n openbank-partners openbank-client -- \
    sh -c '
      for i in $(seq 1 "$1"); do
        curl -sS --max-time 5 \
          -H "Host: governance.openbank.test" \
          -o /dev/null \
          -w "%{http_code}\n" \
          "$2/legacy"
      done
    ' sh "$REQUESTS" "$GOV_URL" \
    | sort | uniq -c
}
```

## 12. Experiment A — Atomic Defaults

### Hipótese

A política definida pelo desenvolvedor deve substituir a política padrão estabelecida no Gateway.

### Execução

```bash
sleep 65

test_governance 20
```

### Resultado obtido

```text
15 200
 5 429
```

### Interpretação

A política corporativa estabelecia um limite padrão de 5 requisições por minuto.

Entretanto, a política mais específica da HTTPRoute estabelecia um limite de 15 requisições por minuto.

O comportamento observado confirmou a precedência da política do desenvolvedor.

**Resultado: PASS.**

## 13. Experiment B — Merged Overrides

### Objetivo

Transformar a regra corporativa em uma regra mandatória, preservando as demais regras não conflitantes da política do desenvolvedor.

### Alteração

```bash
oc patch ratelimitpolicy corporate-governance \
  -n openbank-gateway \
  --type=merge \
  -p '{
    "spec": {
      "defaults": null,
      "overrides": {
        "strategy": "merge",
        "limits": {
          "corporate-limit": {
            "rates": [
              {
                "limit": 5,
                "window": "1m"
              }
            ]
          }
        }
      }
    }
  }'
```

### Manifesto equivalente

O estado final da política corporativa corresponde ao seguinte manifesto:

```yaml
apiVersion: kuadrant.io/v1
kind: RateLimitPolicy
metadata:
  name: corporate-governance
  namespace: openbank-gateway
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: openbank-governance
  overrides:
    strategy: merge
    limits:
      corporate-limit:
        rates:
          - limit: 5
            window: 1m
```

### Control Plane Validation

```bash
oc get ratelimitpolicy corporate-governance \
  -n openbank-gateway -o json \
  | jq '.status'
```

Resultado:

```yaml
conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
  - type: Enforced
    status: "True"
    reason: Enforced
    message: RateLimitPolicy has been successfully enforced
observedGeneration: 2
```

```bash
oc get ratelimitpolicy legacy-developer \
  -n openbank-core -o json \
  | jq '.status'
```

Resultado:

```yaml
conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
  - type: Enforced
    status: "True"
    reason: Enforced
    message: RateLimitPolicy has been partially enforced
observedGeneration: 1
```

### Data Plane Validation

```bash
sleep 65

test_governance 20
```

Resultado obtido:

```text
 5 200
15 429
```

### Interpretação

O limite corporativo prevaleceu sobre a regra conflitante do desenvolvedor.

A mensagem de enforcement parcial indicou que apenas parte da política local permaneceu efetiva.

A confirmação definitiva dessa composição foi realizada através da inspeção do Limitador.

**Resultado: PASS.**

## 14. Limitador Deep Inspection

### Objetivo

Inspecionar as regras de rate limiting efetivamente provisionadas pelo Kuadrant.

```bash
oc get limitador -A
```

Resultado:

```text
NAMESPACE         NAME
kuadrant-system   limitador
```

### Inspecionar limites

```bash
oc get limitador -A -o json | jq '
  .items[] |
  {
    name: .metadata.name,
    namespace: .metadata.namespace,
    limits: [
      .spec.limits[]? |
      select(
        tostring |
        test("corporate-governance|legacy-developer|corporate-limit|application-protection|legacy-governance")
      )
    ]
  }'
```

### Resultado efetivamente observado

```json
{
  "name": "limitador",
  "namespace": "kuadrant-system",
  "limits": [
    {
      "conditions": [
        "descriptors[0][\"limit.application_protection__b12a9ff2\"] == \"1\""
      ],
      "max_value": 100,
      "name": "application-protection",
      "namespace": "openbank-core/legacy-governance",
      "seconds": 60,
      "variables": []
    },
    {
      "conditions": [
        "descriptors[0][\"limit.corporate_limit__f51138c6\"] == \"1\""
      ],
      "max_value": 5,
      "name": "corporate-limit",
      "namespace": "openbank-core/legacy-governance",
      "seconds": 60,
      "variables": []
    }
  ]
}
```

### Effective Policy

| Regra | Limite | Origem | Estado |
|---|---:|---|---|
| corporate-limit | 5/min | Gateway | Preservada |
| corporate-limit | 15/min | HTTPRoute | Sobrescrita |
| application-protection | 100/min | HTTPRoute | Preservada |

### Arquitetura de reconciliação

```mermaid
flowchart TD
    G[Gateway Policy: Corporate Limit 5]
    R[Route Policy: Corporate Limit 15 and Application Protection 100]

    G --> K[Kuadrant Operator]
    R --> K

    K --> M[Policy Merge]

    M --> L[Limitador Configuration]

    L --> C[Corporate Limit 5]
    L --> A[Application Protection 100]
```

### Principais aprendizados

- A composição ocorre entre regras identificadas por nome.
- A precedência não é determinada simplesmente pelo menor valor numérico.
- Regras não conflitantes podem ser preservadas através de Merge.
- O status de enforcement parcial indica que parte da política permanece efetiva.
- A inspeção do Limitador permite confirmar a configuração resultante.
- O campo namespace do limite representa um escopo lógico, não necessariamente um namespace Kubernetes.
- O campo variables permite definir dimensões dos contadores.
- Identificadores internos dos descritores são gerados pelo sistema e não devem ser tratados como interfaces estáveis.

### Limitação do teste

A regra application-protection de 100 requisições por minuto foi confirmada na configuração efetiva.

Seu limiar não foi atingido funcionalmente, pois o limite corporativo de 5 requisições por minuto bloqueava o tráfego anteriormente.

**Resultado: PASS — Composição de políticas confirmada.**

## 15. Troubleshooting

### Incident 01 — HTTPRoute NotAllowedByListeners

#### Sintoma

```yaml
type: Accepted
status: "False"
reason: NotAllowedByListeners
message: kind gateway.networking.k8s.io/v1beta1/HTTPRoute is not allowed
```

O Gateway apresentava:

```text
Accepted=True
Programmed=True
```

Entretanto, o listener apresentava:

```text
Accepted=False
Reason=UnsupportedProtocol
SupportedKinds=[]
AttachedRoutes=0
```

#### Causa raiz

O protocolo foi configurado utilizando letras minúsculas:

```yaml
protocol: http
```

O controlador requer:

```yaml
protocol: HTTP
```

#### Diagnóstico

```bash
oc get gateway openbank-governance \
  -n openbank-gateway -o json \
  | jq '{
    listeners: .spec.listeners,
    conditions: .status.conditions,
    listenerStatus: .status.listeners
  }'
```

Mensagem observada:

```text
protocol "http" is unsupported.
hint: "HTTP" (uppercase) may be supported
```

#### Resolução

```bash
oc patch gateway openbank-governance \
  -n openbank-gateway \
  --type=json \
  -p='[
    {
      "op": "replace",
      "path": "/spec/listeners/0/protocol",
      "value": "HTTP"
    }
  ]'
```

Após a correção, a HTTPRoute apresentou Accepted=True e ResolvedRefs=True.

#### Lição aprendida

Um Gateway com Programmed=True não garante que todos os listeners estejam funcionais.

Devemos inspecionar:

- Gateway.status.conditions
- Gateway.status.listeners
- HTTPRoute.status.parents

Não foi necessário modificar allowedRoutes.kinds ou alterar a versão da HTTPRoute.

**Status: RESOLVED.**

---

### Incident 02 — HTTP 500 / Envoy direct_response

#### Sintoma

```http
HTTP/1.1 500 Internal Server Error
content-length: 0
```

O Gateway original continuava respondendo HTTP 200 para a mesma aplicação.

#### Diagnóstico

```bash
oc logs -n openbank-gateway \
  deployment/openbank-governance-openshift-default \
  --all-containers=true \
  --since=15m \
  --tail=150
```

Evidência do Envoy:

```text
"GET /legacy HTTP/1.1" 500 - direct_response
```

Regra identificada:

```text
openbank-core.legacy-governance.0
```

A rota estava sendo encontrada, porém a resposta era gerada diretamente pelo proxy.

#### Causa raiz

Indentação incorreta de backendRefs.

Configuração incorreta:

```yaml
rules:
  - matches:
    - path:
        type: PathPrefix
        value: /legacy
      backendRefs:
        - name: legacy-api
          port: 8080
```

Configuração correta:

```yaml
rules:
  - matches:
      - path:
          type: PathPrefix
          value: /legacy
    backendRefs:
      - name: legacy-api
        port: 8080
```

O campo backendRefs deve pertencer à regra da HTTPRoute, e não ao objeto de match.

#### Resolução

Corrigir o manifesto e reaplicá-lo.

```bash
oc apply -f manifests/governance/route.yaml
```

Resultado:

```text
HTTP/1.1 200 OK
```

#### Lições aprendidas

- HTTPRoute Accepted=True não garante sucesso no encaminhamento de tráfego.
- O access log do Envoy permite distinguir respostas locais de respostas do backend.
- O hostname experimental não era a causa do problema.
- A validação estrita de manifestos ajuda a identificar campos posicionados incorretamente.
- Não foi necessário reiniciar o Envoy ou componentes do Kuadrant.

### Envoy Access Log Reference

| Response Detail | Significado |
|---|---|
| direct_response | Resposta direta do proxy |
| route_not_found | Rota não encontrada |
| no_healthy_upstream | Ausência de upstream saudável |
| upstream_reset_before_response_started | Conexão com upstream interrompida |
| via_upstream | Resposta recebida do upstream |

**Status: RESOLVED.**

---

### Incident 03 — Test Client Pod Unavailable

#### Sintoma

```text
error: cannot exec into a container in a completed pod;
current phase is Failed
```

Estado observado:

```text
NAME              READY   STATUS
openbank-client   0/1     ContainerStatusUnknown
```

O pod não possuía endereço IP.

#### Resolução

O pod foi excluído e recriado manualmente.

```bash
oc delete pod openbank-client \
  -n openbank-partners
```

```bash
oc run openbank-client \
  -n openbank-partners \
  --image=registry.access.redhat.com/ubi9/ubi-minimal:latest \
  --restart=Never \
  --command -- sleep infinity
```

O novo pod apresentou:

```text
READY=1/1
STATUS=Running
```

#### PodSecurity Warning

A criação do pod gerou avisos relacionados ao perfil restricted:

- allowPrivilegeEscalation
- capabilities.drop
- runAsNonRoot
- seccompProfile

Os avisos não impediram a criação do recurso.

#### Lições aprendidas

- Pods independentes não são recriados automaticamente após exclusão.
- Deployments são mais apropriados para clientes de teste permanentes.
- Avisos de PodSecurity devem ser analisados mesmo quando a criação é permitida.
- A causa original do ContainerStatusUnknown não foi investigada.
- Não existem evidências suficientes para atribuir a falha ao worker node.

**Status: RESOLVED — Cliente recriado.**

## 16. Acceptance Tests

| ID | Teste | Resultado |
|---|---|---|
| GOV-01 | Gateway experimental provisionado | PASS |
| GOV-02 | HTTPRoute associada entre namespaces | PASS |
| GOV-03 | Conectividade interna HTTP | PASS |
| GOV-04 | Recuperação de UnsupportedProtocol | PASS |
| GOV-05 | Recuperação de Envoy HTTP 500 | PASS |
| GOV-06 | Atomic Defaults — precedência do desenvolvedor | PASS |
| GOV-07 | Merged Overrides — precedência corporativa | PASS |
| GOV-08 | Enforcement parcial da política local | PASS |
| GOV-09 | Preservação de regra não conflitante no Limitador | PASS |
| GOV-10 | Recuperação do cliente de testes | PASS |

**Resultado funcional: 10/10 critérios aprovados.**

A execução do cleanup e o teste final de regressão das APIs originais são atividades de encerramento ainda pendentes de confirmação.

## 17. Test Results Summary

| Experimento | Requests | HTTP 200 | HTTP 429 |
|---|---:|---:|---:|
| Atomic Defaults | 20 | 15 | 5 |
| Merged Overrides | 20 | 5 | 15 |
| Total | 40 | 20 | 20 |

Todas as respostas observadas nessas duas baterias corresponderam aos comportamentos esperados.

## 18. Cleanup

Remover os recursos experimentais:

```bash
oc delete ratelimitpolicy legacy-developer \
  -n openbank-core

oc delete ratelimitpolicy corporate-governance \
  -n openbank-gateway

oc delete httproute legacy-governance \
  -n openbank-core

oc delete gateway openbank-governance \
  -n openbank-gateway
```

Preservar os manifestos para reprodução futura.

### Regression Test

```bash
curl -sS -o /dev/null \
  -w 'Legacy API: HTTP %{http_code}\n' \
  "${BASE_URL}/legacy"

check_access "Customers API" /customers "$API_KEY"

check_access "Accounts API" /accounts "$API_KEY_ACCOUNTS"

refresh_tokens && \
  test_payment "Payments API" "$TOKEN_FINTECH"
```

Resultado esperado: HTTP 200, considerando credenciais válidas e franquias disponíveis.

Status do cleanup e regressão: PENDING.

## 19. Repository Structure

```text
manifests/
└── governance/
    ├── gateway.yaml
    ├── route.yaml
    ├── corporate-policy.yaml
    └── developer-policy.yaml
```

O arquivo corporate-policy.yaml contém originalmente a estratégia Atomic Defaults. A estratégia Merged Overrides foi aplicada através de patch.

Para reprodução, manter o manifesto inicial e utilizar o patch documentado neste README.

## 20. Business Value

A governança hierárquica permite:

- Administração centralizada de políticas corporativas.
- Delegação de responsabilidades entre equipes.
- Redução da necessidade de administrar individualmente cada API.
- Padronização de controles de consumo.
- Proteção da infraestrutura compartilhada.
- Autonomia controlada dos desenvolvedores.
- Auditoria da configuração efetiva de enforcement.

A proteção depende também da configuração adequada de RBAC e do controle sobre os caminhos de acesso aos serviços.

O experimento validou a precedência das políticas, mas não constituiu um teste adversarial de permissões RBAC ou proteção contra bypass.

## 21. Key Takeaways

1. Defaults estabelecem comportamentos padrão.
2. Overrides permitem estabelecer políticas superiores mandatórias.
3. Atomic substitui conjuntos de regras.
4. Merge permite composição de regras.
5. Regras com nomes conflitantes são resolvidas segundo a precedência.
6. Enforcement parcial não representa necessariamente uma falha.
7. O Limitador permite inspecionar os limites resultantes.
8. O status do Control Plane deve ser complementado por testes do Data Plane.
9. O status individual dos listeners é relevante para troubleshooting.
10. A validação estrutural dos manifestos deve fazer parte do processo operacional.

## 22. References

- Red Hat Connectivity Link 1.5 — Administer
- Red Hat Connectivity Link 1.5 — Reference
- Red Hat Connectivity Link 1.5 — Troubleshoot
- Kubernetes Gateway API
- Kuadrant Policy Hierarchy
- Limitador

## 23. Module Status

**Module 06 — Gateway Governance and Policy Hierarchy**

Functional validation: COMPLETE.

Documentation: COMPLETE.

Cleanup and final regression: PENDING CONFIRMATION.

Next Module: Module 07 — DNS and TLS Management.
