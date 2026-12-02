# Módulo 05 — Catálogo, credenciais e planos de consumo

[Anterior](../04-trafego/README.md) · [Índice](../../README.md)

## Objetivo e pré-requisitos

Transformar customers em uma API descoberta e consumida por parceiros, com aprovação explícita e limites por plano. O proprietário será `user1`; o consumidor, `user2`. Pré-requisitos: módulos anteriores, customers restaurado para v1, plugin de console, identidades funcionais e administrador para as tarefas de plataforma. Execute comandos em `openbank-lab/`.

A publicação no catálogo não autentica tráfego por si só. São necessários produto, credencial, aprovação, seleção correta dos Secrets e AuthPolicy aplicada ao caminho consumido.

## 1. Preparar permissões do catálogo

Os registros históricos criaram roles de catálogo, mas o manifesto completo não está versionado. Para tornar esta etapa reproduzível, o administrador pode aplicar as roles abaixo. Elas são específicas do exercício e não devem substituir roles corporativas existentes com outros nomes.

```bash
cat <<'YAML' | oc apply -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: openbank-catalog-reader
rules:
  - apiGroups: [devportal.kuadrant.io]
    resources: [apiproducts]
    verbs: [get, list, watch]
  - apiGroups: [extensions.kuadrant.io]
    resources: [planpolicies]
    verbs: [get, list, watch]
  - apiGroups: [kuadrant.io]
    resources: [authpolicies, ratelimitpolicies]
    verbs: [get, list, watch]
  - apiGroups: [gateway.networking.k8s.io]
    resources: [httproutes, gateways]
    verbs: [get, list, watch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: openbank-product-owner
rules:
  - apiGroups: [devportal.kuadrant.io]
    resources: [apiproducts, apikeyapprovals]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: [devportal.kuadrant.io]
    resources: [apikeyrequests]
    verbs: [get, list, watch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: openbank-key-consumer
rules:
  - apiGroups: [devportal.kuadrant.io]
    resources: [apikeys]
    verbs: [get, list, watch, create, update, patch, delete]
  - apiGroups: ['']
    resources: [secrets]
    verbs: [get, list, watch, create, update, patch, delete]
YAML
oc create clusterrolebinding openbank-catalog-reader \
  --clusterrole=openbank-catalog-reader --user=user1 --user=user2 \
  --dry-run=client -o yaml | oc apply -f -
oc create rolebinding openbank-product-owner --clusterrole=openbank-product-owner \
  --user=user1 -n openbank-core --dry-run=client -o yaml | oc apply -f -
oc create rolebinding openbank-key-consumer --clusterrole=openbank-key-consumer \
  --user=user2 -n openbank-partners --dry-run=client -o yaml | oc apply -f -
oc auth can-i create apiproducts.devportal.kuadrant.io -n openbank-core --as=user1
oc auth can-i create apikeys.devportal.kuadrant.io -n openbank-partners --as=user2
oc auth can-i get secrets -n openbank-partners --as=user1
oc auth can-i create apikeyapprovals.devportal.kuadrant.io -n openbank-core --as=user2
```

Espere `yes`, `yes`, `no`, `no`, se não houver concessões adicionais. A role de consumidor permite administrar todos os Secrets no namespace de parceiros; use esse namespace apenas com participantes que possam compartilhar esse escopo.

## 2. Proteger customers e anunciar os planos

```bash
oc explain authpolicy.spec --recursive
oc explain planpolicy.spec --recursive
oc apply --dry-run=server -f manifests/policies/customers-auth.yaml
oc apply -f manifests/policies/customers-auth.yaml
oc apply --dry-run=server -f manifests/policies/customers-plans.yaml
oc apply -f manifests/policies/customers-plans.yaml
oc get authpolicy customers-auth -n openbank-core -o json | jq '.status.conditions'
oc get planpolicy customers-plans -n openbank-core -o yaml
curl -i "${BASE_URL}/customers"
```

Sem credencial, espere 401 após a política estar efetivamente aplicada. A AuthPolicy do repositório usa `Authorization: Bearer <chave>`; o prefixo `APIKEY` encontrado em registros antigos não corresponde a essa configuração.

| Plano | Limite configurado |
| --- | --- |
| bronze | 5 requisições / 1 minuto |
| silver | 20 requisições / 1 minuto |
| gold | 100 requisições / 1 minuto |

Os predicados consultam `secret.kuadrant.io/plan-id` na identidade autenticada. A existência de planos no YAML não prova enforcement: confira status e execute o teste de limite. Verifique na documentação da versão instalada a disponibilidade e o suporte das extensões alpha usadas no laboratório.

## 3. Publicar a documentação e o produto

```bash
oc apply -f manifests/api-management/customers-documentation.yaml
curl -sS "${BASE_URL}/documentation/customers/openapi.json" | jq '.info'
oc explain apiproduct.spec --recursive
```

A rota de documentação reescreve o caminho para `/openapi.json`. Ela não é alvo da AuthPolicy de customers; neste desenho a especificação fica pública. Confira se esse é o comportamento desejado para seu laboratório.

No console, entre como `user1`, selecione `openbank-core` e abra **Connectivity Link → API Products**. Crie um produto pelo formulário da versão instalada com:

| Campo lógico | Valor |
| --- | --- |
| Nome de apresentação | OpenBank Customers API |
| HTTPRoute | `customers` em `openbank-core` |
| Publicação | Published |
| Aprovação | Manual |
| Documentação | `${BASE_URL}/documentation/customers/openapi.json`, usando a URL expandida |
| Contato | Equipe Core Banking |

Os textos dos campos podem variar. Confira o YAML gerado antes de salvar. O repositório não preserva um manifesto de APIProduct; por isso esta etapa usa o formulário e o schema instalado, sem presumir campos de uma versão diferente.

Como administrador, descubra o **nome técnico** criado e ajuste o seletor da AuthPolicy:

```bash
oc get apiproducts -n openbank-core
export API_PRODUCT_NAME='substitua-pelo-nome-tecnico-exibido'
# Substitua a variável acima antes de continuar.
PATCH=$(jq -n --arg product "$API_PRODUCT_NAME" \
  '{spec:{rules:{authentication:{"api-key":{apiKey:{selector:{matchLabels:{"devportal.kuadrant.io/apiproduct":$product}}}}}}}}')
oc patch authpolicy customers-auth -n openbank-core --type=merge -p "$PATCH"
oc get authpolicy customers-auth -n openbank-core -o json | jq '.spec,.status.conditions'
```

O YAML inicial seleciona `openbank-customers`, mas a execução histórica gerou `openbank-customers-api-9175`. Usar o nome de apresentação ou copiar esse sufixo histórico pode fazer a autenticação falhar mesmo com uma chave aprovada.

## 4. Solicitar e aprovar uma credencial

Entre como `user2` no console, no namespace `openbank-partners`. No catálogo, localize o produto e solicite uma chave chamada `fintech-customers-lookup`, plano silver, justificando consulta de dados de clientes. Confira as instruções do formulário para criar ou selecionar o Secret da credencial. Aguarde o estado pendente.

Entre como `user1`, no namespace `openbank-core`, abra **API Key Approvals**, analise a solicitação e aprove. Depois volte à sessão de `user2` e obtenha a chave conforme a interface. Não crie manualmente APIKeyRequests espelhados nem Secrets de enforcement.

```bash
oc get apikeys -n openbank-partners
oc get apikeyrequests -n openbank-core
oc get apikeyapprovals -n openbank-core
oc get apikeys -n openbank-partners -o json \
  | jq '.items[] | {name:.metadata.name, product:.spec.apiProductRef, plan:.spec.planTier, secretRef:.spec.secretRef, conditions:.status.conditions}'
```

O consumidor mantém APIKey e Secret em seu namespace. O proprietário acompanha a solicitação espelhada e decide o acesso sem precisar ler a chave.

## 5. Diagnosticar a seleção de credenciais

Como administrador, liste somente metadados dos Secrets usados no enforcement:

```bash
oc get secrets -A \
  -l "kuadrant.io/apikey=true,devportal.kuadrant.io/enforcement=true,devportal.kuadrant.io/apiproduct-namespace=openbank-core,devportal.kuadrant.io/apiproduct=${API_PRODUCT_NAME}" \
  --show-labels
```

Nos registros desse ambiente, Secrets de enforcement apareceram em `kuadrant-system`, e não em `openbank-core`. Não conclua que a chave está ausente por pesquisar somente no namespace do produto. `allNamespaces: false` deve ser interpretado junto à configuração de autenticação gerada e ao namespace do Authorino; não altere para `true` sem investigar o escopo.

Se houver erro, confira o recurso gerado sem exibir valores de Secrets:

```bash
oc get authconfigs.authorino.kuadrant.io -A
oc get authpolicy customers-auth -n openbank-core -o yaml
```

Inspecione o AuthConfig relacionado: seletor, namespace de busca e prefixo de credencial. `Accepted=True` e `Enforced=True` na política não comprovam que um Secret compatível foi encontrado para a chave testada.

## 6. Consumir e testar o limite

No Bash, leia a chave sem registrá-la como literal no histórico:

```bash
read -r -s -p 'Chave aprovada: ' API_KEY
printf '\n'
export API_KEY
curl -i "${BASE_URL}/customers" -H "Authorization: Bearer ${API_KEY}"
for i in $(seq 1 25); do
  curl -sS -o /dev/null -w '%{http_code}\n' \
    "${BASE_URL}/customers" -H "Authorization: Bearer ${API_KEY}"
done | sort | uniq -c
```

Espere HTTP 200 para chave aprovada e, quando o limite silver for atingido dentro da janela, HTTP 429. Chamadas anteriores podem ter consumido a cota. A distribuição das respostas depende do contador e da janela efetivamente configurados; investigue os recursos de rate limit gerados se nunca houver 429.

## 7. Negar uma solicitação e revogar outra

Como `user2`, solicite uma segunda chave para exportação em massa, com o nome `unapproved-bulk-export` e plano gold. Como `user1`, negue e informe que exportação em massa está fora do escopo dessa API. Confirme a decisão em APIKeyApproval e a indisponibilidade de acesso para essa solicitação.

Crie também uma segunda credencial de consulta, aprove-a, comprove 200 e revogue-a pelo console. Teste novamente até observar a reconciliação e o 401, mantendo a primeira chave aprovada como controle. Não copie a primeira chave para testar a solicitação negada: isso testaria outra identidade.

A evidência histórica mostra uma segunda chave passando de 200 para 401, enquanto a primeira permaneceu com 200. Não há garantia de revogação instantânea; registre o intervalo observado e verifique controller, Secret de enforcement e cache se o acesso persistir.

```bash
oc get apikeyapprovals -n openbank-core -o json \
  | jq '.items[] | {name:.metadata.name, approved:.spec.approved, reason:.spec.reason, reviewedBy:.spec.reviewedBy, reviewedAt:.spec.reviewedAt}'
unset API_KEY
```

## Troubleshooting

| Sintoma | Verificação |
| --- | --- |
| Produto não aparece | Published, namespace, RBAC e plugin do console |
| Aprovada, mas retorna 401 | Nome técnico no seletor, prefixo Bearer, Secret de enforcement e escopo do AuthConfig |
| Chave sem aprovação acessa API | AuthPolicy realmente aplicada à HTTPRoute consumida e seleção limitada a enforcement |
| Sempre 200, nunca 429 | Annotation do plano, predicados, condições e rate limit gerado |
| Revogada ainda acessa | Reconciliação, chave realmente usada e estado dos componentes |
| 404 na documentação | HTTPRoute específica, hostname e URLRewrite |

## Conclusão do curso

- [ ] Proprietário e consumidor trabalham em escopos distintos.
- [ ] Produto publicado e documentação acessível.
- [ ] Sem chave ou com chave inválida: 401.
- [ ] Chave aprovada: 200; excesso de consumo: 429.
- [ ] Solicitação indevida negada e segunda chave revogada.
- [ ] Chave de controle continua válida após revogação da outra.

Evidências: [políticas e diagnóstico](../../outputs/modulo-05-3), [aprovação, negação e revogação](../../outputs/modulo-05-7). O exercício de limite deve ser registrado em uma nova execução: os resultados históricos não bastam para afirmar que todos os planos foram testados.

Exercício final: apresente a jornada de um parceiro desde a descoberta da API até a revogação de acesso. Para cada etapa, identifique o recurso Kubernetes, a persona responsável e a evidência que comprova o resultado.

[Anterior](../04-trafego/README.md) · [Voltar ao índice](../../README.md)

## LAB 05.14 — Rate Limiting individual por assinatura

### Objetivo

Demonstrar como implementar limites de consumo individuais por API Key, utilizando credenciais administradas pelo Developer Portal do Red Hat Connectivity Link 1.5.

### Contexto de negócio

Em uma plataforma corporativa de API Management, cada aplicação consumidora pode precisar de uma franquia de consumo independente, mesmo quando várias aplicações pertencem ao mesmo plano de serviço.

### Descobertas durante o laboratório

- A PlanPolicy gera automaticamente uma RateLimitPolicy.
- A RateLimitPolicy gerada possui uma OwnerReference para a PlanPolicy.
- Os limites nativos da PlanPolicy são compartilhados entre consumidores do mesmo plano.
- A classificação do plano é disponibilizada pelo Authorino através do atributo `auth.kuadrant.plan`.
- O schema da PlanPolicy 1.5 não permite configurar contadores individuais diretamente.
- Uma RateLimitPolicy superior com expressões CEL inválidas pode comprometer o enforcement das políticas subordinadas.
- O estado Ready de um APIProduct não garante que suas políticas de consumo estejam operacionais.

### Experimento inicial

Foi utilizada uma RateLimitPolicy no Gateway com `overrides.strategy: merge`, tentando substituir os limites compartilhados por contadores individuais.

O experimento apresentou os seguintes problemas:

- InvalidCelExpression na política superior.
- RateLimitPolicy subordinada com reason Overridden.
- PlanPolicy com Accepted=False.

O rollback foi realizado removendo exclusivamente a política experimental. A reconciliação automática restaurou o enforcement original, comprovado por 20 respostas HTTP 200 e 5 respostas HTTP 429 em 25 requisições.

### Arquitetura alternativa

Foi criada uma HTTPRoute independente, utilizando o mesmo backend da Customers API e reutilizando intencionalmente as credenciais aprovadas pelo Developer Portal.

| Componente | Configuração |
|---|---|
| HTTPRoute | customers-individual |
| Endpoint | /individual/customers |
| AuthPolicy | customers-individual-auth |
| RateLimitPolicy | customers-individual-limits |
| Backend | customers-api:8080 |
| Namespace | openbank-core |

A AuthPolicy exporta os atributos autenticados `plan` e `subscription_id`.

O identificador da assinatura é composto pelo namespace consumidor e pelo nome do recurso APIKey. A RateLimitPolicy utiliza esse identificador como contador dinâmico.

### Limites configurados

| Plano | Franquia individual proposta |
|---|---:|
| Bronze | 5 req/min |
| Silver | 20 req/min |
| Gold | 100 req/min |
| Limite compartilhado da rota experimental | 500 req/min |

### Evidências coletadas

Data: 01/12/2026.

- AuthPolicy: Accepted=True.
- AuthPolicy: Enforced=True.
- RateLimitPolicy: Accepted=True.
- RateLimitPolicy: Enforced=True.
- Validação funcional dos contadores individuais: pendente.

### Considerações arquiteturais

A implementação demonstra uma alternativa baseada em RateLimitPolicy personalizada. Não representa uma capacidade nativa de franquias individuais da PlanPolicy.

A rota experimental não está associada ao APIProduct original, embora reutilize suas credenciais.

A PlanPolicy está classificada como Technology Preview no RHCL 1.5.

O laboratório deve ser utilizado para avaliar mecanismos de rate limiting e composição de identidades, sem assumir equivalência funcional completa com os Application Plans do Red Hat 3scale.

### Critérios de aceite

- [x] Identificar a RateLimitPolicy gerada pela PlanPolicy.
- [x] Comprovar o compartilhamento de limites entre consumidores.
- [x] Comprovar o isolamento entre planos.
- [x] Investigar conflitos de políticas hierárquicas.
- [x] Realizar rollback e recuperar o enforcement.
- [x] Criar AuthPolicy independente.
- [x] Criar RateLimitPolicy com contadores individuais.
- [ ] Comprovar franquias independentes por API Key.
- [ ] Comprovar proteção contra manipulação de identidade por headers.
- [ ] Comprovar revogação da credencial nos dois endpoints.

---

## LAB 05.15 — Automatic API Key Approval

### Objetivo

Demonstrar um modelo de autosserviço no qual consumidores autorizados podem solicitar credenciais sem depender de uma aprovação manual do API Owner.

### Configuração

Publicamos um segundo API Product, utilizando a Accounts API.

| Atributo | Configuração |
|---|---|
| APIProduct | openbank-accounts |
| Namespace | openbank-core |
| Display Name | OpenBank Accounts API |
| HTTPRoute | accounts |
| AuthPolicy | accounts-auth |
| PlanPolicy | accounts-plans |
| Approval Mode | automatic |
| Authentication | API Key |
| Service Tier | Standard |
| Rate Limit | 30 requests/minute |
| Consumer | user2 |
| Consumer Namespace | openbank-partners |
| APIKey | fintech-accounts-lookup |

### Enforcement Secret

O Developer Portal Controller criou automaticamente o seguinte Secret no namespace `kuadrant-system`:

```yaml
metadata:
  name: devportal-openbank-partners-fintech-accounts-lookup-c45ddf9c
  labels:
    authorino.kuadrant.io/managed-by: authorino
    devportal.kuadrant.io/apikey: fintech-accounts-lookup
    devportal.kuadrant.io/apikey-namespace: openbank-partners
    devportal.kuadrant.io/apiproduct: openbank-accounts
    devportal.kuadrant.io/apiproduct-namespace: openbank-core
    devportal.kuadrant.io/enforcement: "true"
    kuadrant.io/apikey: "true"
  annotations:
    secret.kuadrant.io/plan-id: standard
```

### Principais aprendizados

- API Products podem possuir diferentes modelos de aprovação.
- A aprovação automática elimina a necessidade de intervenção humana no provisionamento da credencial.
- A arquitetura continua respeitando a segregação entre namespaces de consumidores, proprietários e enforcement.
- O Developer Portal Controller realiza a reconciliação necessária para disponibilizar a credencial ao Authorino.
- O plano associado à credencial é representado por uma annotation no Enforcement Secret.

### Resultado

**PASS — Credencial provisionada e consumo funcional da Accounts API validado.**

---

## LAB 05.16 — API Product Isolation

### Objetivo

Validar que credenciais associadas a um API Product não podem ser utilizadas indiscriminadamente para consumir outros produtos publicados no mesmo Gateway.

### Arquitetura

```mermaid
flowchart TD
    C[API Consumers] --> G[OpenBank Gateway]

    G --> CA[Customers AuthPolicy]
    G --> AA[Accounts AuthPolicy]
    G --> IA[Individual Customers AuthPolicy]

    CA --> CS[Customers Enforcement Secrets]
    IA --> CS
    AA --> AS[Accounts Enforcement Secrets]

    CA --> CB[Customers API]
    IA --> CB
    AA --> AB[Accounts API]
```

A segregação foi implementada através dos seletores de Secrets nas AuthPolicies, incluindo os seguintes labels:

```yaml
devportal.kuadrant.io/enforcement: "true"
devportal.kuadrant.io/apiproduct-namespace: openbank-core
devportal.kuadrant.io/apiproduct: openbank-accounts
kuadrant.io/apikey: "true"
```

### Testes realizados

| Credencial | Endpoint | HTTP | Resultado |
|---|---|---:|---|
| Customers API Key | /customers | 200 | PASS |
| Customers API Key | /accounts | 401 | PASS |
| Accounts API Key | /accounts | 200 | PASS |
| Accounts API Key | /customers | 401 | PASS |
| Sem credencial | /customers | 401 | PASS |
| Sem credencial | /accounts | 401 | PASS |
| Accounts API Key | /individual/customers | 401 | PASS |

### Validação do Rate Limit Standard

Foram realizadas 40 requisições à Accounts API dentro da janela de consumo.

```text
=== ACCOUNTS - STANDARD ===
30 200
10 429
```

### Resultado

**PASS — 7/7 testes de isolamento e rate limiting Standard validados.**

### Principais aprendizados

Uma infraestrutura compartilhada de Gateway, Authorino e Limitador não implica compartilhamento indiscriminado das credenciais.

O isolamento lógico entre produtos depende da configuração correta das AuthPolicies e dos respectivos seletores de identidade.

---

## LAB 05.17 — API Key Lifecycle Management

### Objetivo

Explorar o ciclo de vida de credenciais administradas pelo Developer Portal, incluindo rejeição de solicitações e revogação de acessos anteriormente concedidos.

### Fluxo conceitual

```mermaid
flowchart TD
    R[API Key Request] --> P[Pending]
    P -->|Approve| A[Active]
    P -->|Deny| D[Denied]
    A -->|Revoke| V[Revoked]
    A -.->|Expiration| E[Expired]
```

A expiração foi mantida como exercício complementar, ainda não validado.

### LAB 05.17-A — Rejeição de solicitação

O consumidor solicitou uma credencial para a Customers API utilizando um caso de uso incompatível com as políticas de negócio.

O API Owner rejeitou a solicitação através da interface de API Key Approvals.

Foram explorados os seguintes recursos:

- APIKey
- APIKeyRequest
- APIKeyApproval
- Enforcement Secret

Comportamento esperado:

- A solicitação é registrada.
- O proprietário consegue analisar o caso de uso.
- O proprietário pode rejeitar o pedido.
- Uma solicitação rejeitada não concede acesso autorizado à API.

**Resultado: PASS — Rejeição funcional confirmada durante o laboratório.**

### LAB 05.17-B — Revogação de credencial

Utilizamos a credencial:

```text
fintech-customers-lookup-03
```

Essa credencial pertencia ao plano Silver da Customers API.

A revogação foi realizada após a validação dos experimentos de franquias individuais.

O cenário utilizava dois endpoints associados ao mesmo conjunto de identidades:

```text
/customers
/individual/customers
```

O objetivo foi demonstrar que a revogação centralizada da identidade também afeta o endpoint experimental que utiliza RateLimitPolicy personalizada.

### Principais aprendizados

- Rejeitar uma solicitação é diferente de revogar uma credencial ativa.
- O proprietário da API pode controlar o acesso através do Developer Portal.
- A reutilização das identidades em políticas customizadas deve preservar o ciclo de vida da credencial.
- Não é necessário recriar todas as credenciais para revogar o acesso de um consumidor específico.

**Resultado: PASS — Revogação da credencial Silver 03 confirmada pelo executor do laboratório.**

### LAB 05.17-C — Expiração de credenciais

O schema instalado disponibiliza o campo:

```yaml
spec:
  expiresAt: <timestamp>
```

Entretanto, a existência desse campo não comprova que a expiração seja efetivamente aplicada no Data Plane.

O teste deverá avaliar:

- Estado da APIKey após a expiração.
- Comportamento do Enforcement Secret.
- Rejeição de requisições utilizando uma credencial expirada.

**Resultado: BACKLOG — Teste exploratório não executado.**

---

## LAB 05.18 — OAuth2, OIDC e JWT Authentication

### Objetivo

Integrar o Red Hat Connectivity Link ao Red Hat Build of Keycloak para demonstrar autenticação de aplicações através de tokens JWT e autorização baseada em roles.

O exercício foi realizado sem modificar o código-fonte da Payments API.

### Componentes utilizados

| Componente | Versão ou configuração |
|---|---|
| Red Hat OpenShift | 4.20 |
| Red Hat Connectivity Link | 1.5.0 |
| RHBK Operator | 26.6.9-opr.2 |
| Keycloak Namespace | rhbk |
| Keycloak Instance | keycloak |
| Keycloak Realm | openbank |
| OAuth2 Grant Type | client_credentials |
| Authentication Engine | Authorino |
| Authorization Language | CEL |

### Arquitetura

```mermaid
flowchart TD
    F[Fintech Application]
    A[Audit Application]
    B[Banking Administration]

    F --> K[Red Hat Build of Keycloak]
    A --> K
    B --> K

    K -->|JWT Access Token| F
    K -->|JWT Access Token| A
    K -->|JWT Access Token| B

    F --> G[OpenBank Gateway]
    A --> G
    B --> G

    G <-->|External Authorization| AU[Authorino]
    AU -.->|OIDC Discovery and JWKS| K

    G --> P[Payments API]
    P --> FR[Fraud Detection API]
```

### Conceitos fundamentais

| Conceito | Responsabilidade |
|---|---|
| OAuth2 | Framework para concessão de acesso a recursos protegidos |
| OpenID Connect | Camada de identidade construída sobre OAuth2 |
| JWT | Formato de token que pode transportar claims assinados |
| Authentication | Confirmar a validade da identidade |
| Authorization | Determinar quais operações a identidade pode executar |
| JWKS | Disponibilizar chaves públicas para validação criptográfica |
| CEL | Avaliar condições declarativas de autorização |

### LAB 05.18-A — Keycloak Preflight

Validamos a disponibilidade da instância do Keycloak.

```bash
oc get keycloak keycloak -n rhbk -o json \
  | jq '.status'
```

Resultados:

```text
Ready=True
HasErrors=False
RollingUpdate=False
Instances=1
```

Também foi observado um aviso informando que o ServiceMonitor não seria criado porque `metrics-enabled` não estava habilitado.

A integração com métricas será tratada posteriormente no módulo de observabilidade.

### Variáveis do ambiente

```bash
export KC_BASE=https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io

export KC_REALM=openbank

export KC_ISSUER="${KC_BASE}/realms/${KC_REALM}"

export KC_TOKEN_ENDPOINT="${KC_ISSUER}/protocol/openid-connect/token"

export BASE_URL=https://api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io
```

### LAB 05.18-B — Realm, Clients e Roles

Criamos um Realm dedicado chamado `openbank`.

Foram configuradas três aplicações consumidoras.

| OAuth2 Client | Realm Role |
|---|---|
| fintech-payments | payments-writer |
| audit-application | payments-reader |
| banking-admin | payments-admin |

Os clients utilizam Client Credentials Flow, com autenticação do client e Service Accounts habilitados.

A aplicação de auditoria não deve possuir autorização para realizar pagamentos.

### LAB 05.18-C — Custom Audience Mapper

Durante a inspeção inicial do JWT, identificamos:

```json
{
  "aud": "account",
  "azp": "fintech-payments"
}
```

A audience não correspondia ao recurso que pretendíamos proteger.

Criamos um Client Scope:

```text
openbank-payments-scope
```

Configuração do mapper:

| Campo | Valor |
|---|---|
| Mapper Name | payments-audience |
| Mapper Type | Audience |
| Included Client Audience | Vazio |
| Included Custom Audience | openbank-payments |
| Add to Access Token | ON |
| Add to ID Token | OFF |

O Client Scope foi associado às aplicações consumidoras como Default Scope.

Após essa configuração, os tokens passaram a apresentar:

```json
{
  "aud": [
    "openbank-payments",
    "account"
  ],
  "azp": "fintech-payments"
}
```

**Descoberta importante:** a utilização de Included Custom Audience permite representar a Payments API sem criar obrigatoriamente um client adicional chamado `openbank-payments` no Keycloak.

O Authorino pode validar a audience através do claim presente no JWT.

### LAB 05.18-D — Token Acquisition

Criamos funções reutilizáveis para emissão e inspeção dos tokens.

```bash
get_token() {
  local CLIENT_ID="$1"
  local CLIENT_SECRET="$2"

  curl -fsS \
    -X POST "${KC_TOKEN_ENDPOINT}" \
    --data-urlencode 'grant_type=client_credentials' \
    --data-urlencode "client_id=${CLIENT_ID}" \
    --data-urlencode "client_secret=${CLIENT_SECRET}" \
    | jq -er '.access_token'
}
```

Os Client Secrets são carregados interativamente no terminal. Não devem ser armazenados no Git.

```bash
read -s "KC_SECRET_FINTECH?Fintech Client Secret: "
echo

read -s "KC_SECRET_AUDIT?Audit Client Secret: "
echo

read -s "KC_SECRET_ADMIN?Admin Client Secret: "
echo
```

A sintaxe de `read` acima considera o shell Zsh utilizado no macOS.

Função para decodificação dos claims:

```bash
decode_jwt() {
  printf '%s' "$1" | python3 -c '
import sys, json, base64

token = sys.stdin.read().strip()
payload = token.split(".")[1]
payload += "=" * (-len(payload) % 4)

print(json.dumps(
    json.loads(base64.urlsafe_b64decode(payload)),
    indent=2
))
'
}
```

A decodificação local não realiza validação criptográfica da assinatura.

### Renovação de tokens

```bash
refresh_tokens() {
  TOKEN_FINTECH=$(get_token \
    fintech-payments "$KC_SECRET_FINTECH") || return 1

  TOKEN_AUDIT=$(get_token \
    audit-application "$KC_SECRET_AUDIT") || return 1

  TOKEN_ADMIN=$(get_token \
    banking-admin "$KC_SECRET_ADMIN") || return 1

  echo "All access tokens successfully renewed"
}
```

### Inspeção dos claims

```bash
refresh_tokens

decode_jwt "$TOKEN_FINTECH" | jq '{
  iss,
  aud,
  azp,
  sub,
  roles: .realm_access.roles,
  issuedAt: (.iat | todateiso8601),
  expiresAt: (.exp | todateiso8601),
  remainingSeconds: (.exp - now | floor)
}'
```

Nunca publicar Client Secrets ou tokens completos no README.

---

### LAB 05.18-E — JWT Authentication e CEL Authorization

A Payments API foi protegida através da seguinte AuthPolicy consolidada:

```yaml
apiVersion: kuadrant.io/v1
kind: AuthPolicy
metadata:
  name: payments-auth
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: payments
  rules:
    authentication:
      keycloak-jwt:
        jwt:
          issuerUrl: https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io/realms/openbank
          issuer: https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io/realms/openbank
          audiences:
            - openbank-payments
        credentials:
          authorizationHeader:
            prefix: Bearer
    authorization:
      payments-role-check:
        patternMatching:
          patterns:
            - predicate: |
                has(auth.identity.realm_access) &&
                has(auth.identity.realm_access.roles) &&
                auth.identity.realm_access.roles.exists(
                  role,
                  role == "payments-writer" ||
                  role == "payments-admin"
                )
```

### Responsabilidades da política

- Localizar as chaves públicas do Keycloak.
- Validar criptograficamente o JWT.
- Validar explicitamente o issuer esperado.
- Validar a audience configurada.
- Rejeitar tokens expirados.
- Autorizar somente identidades com as roles `payments-writer` ou `payments-admin`.

### Authentication versus Authorization

```mermaid
flowchart TD
    R[POST /payments] --> J{JWT válido?}

    J -->|Não| U[HTTP 401 Unauthorized]
    J -->|Sim| C{Role autorizada?}

    C -->|Não| F[HTTP 403 Forbidden]
    C -->|Sim| P[Payments API]

    P --> FR[Fraud Detection API]
    FR --> O[HTTP 200 OK]
```

### Função de testes

```bash
test_payment() {
  local LABEL="$1"
  local TOKEN="$2"

  printf "%-45s" "$LABEL"

  local -a AUTH_ARGS

  AUTH_ARGS=()

  if [ -n "$TOKEN" ]; then
    AUTH_ARGS=(-H "Authorization: Bearer ${TOKEN}")
  fi

  curl -sS --max-time 10 \
    -X POST "${BASE_URL}/payments" \
    -H 'Content-Type: application/json' \
    "${AUTH_ARGS[@]}" \
    -d '{
      "account_id": "A001",
      "amount": 100,
      "currency": "BRL"
    }' \
    -o /dev/null \
    -w 'HTTP %{http_code}\n'
}
```

### Validação funcional

```bash
refresh_tokens && {
  test_payment "No token" ""
  test_payment "Invalid token" "invalid-token"
  test_payment "Fintech - writer" "$TOKEN_FINTECH"
  test_payment "Audit - reader" "$TOKEN_AUDIT"
  test_payment "Administration - admin" "$TOKEN_ADMIN"
  test_payment "Customers API Key" "$API_KEY"
  test_payment "Accounts API Key" "$API_KEY_ACCOUNTS"
}
```

Resultado efetivamente obtido:

```text
All access tokens successfully renewed
No token                    HTTP 401
Invalid token               HTTP 401
Fintech - writer            HTTP 200
Audit - reader              HTTP 403
Administration - admin      HTTP 200
Customers API Key           HTTP 401
Accounts API Key            HTTP 401
```

### Critérios de aceite

| Critério | Resultado |
|---|---|
| Keycloak disponível | PASS |
| Client Credentials Flow | PASS |
| Custom Audience Mapper | PASS |
| JWT Authentication | PASS |
| Rejeição de token expirado | PASS |
| Autorização baseada em roles | PASS |
| Rejeição de tokens inválidos | PASS |
| Rejeição de API Keys de outros produtos | PASS |
| AuthPolicy Accepted=True | PASS |
| AuthPolicy Enforced=True | PASS |
| AuthConfig Ready=True | PASS |

**Resultado: PASS — 7/7 testes funcionais finais.**

Os testes negativos isolados de issuer e audience incorretos continuam no backlog, apesar de ambos os requisitos estarem configurados.

---

## Troubleshooting — Lições aprendidas durante o LAB 05.18

### Incidente 01 — Todos os consumidores retornando HTTP 401

#### Sintoma

Aplicações com roles aparentemente corretas também recebiam HTTP 401.

#### Causa raiz

Os tokens utilizados durante os testes estavam expirados.

Logs do Authorino:

```text
oidc: token is expired
```

#### Diagnóstico

- Inspeção dos claims `iat` e `exp`.
- Verificação da validade temporal.
- Inspeção da AuthPolicy.
- Inspeção da AuthConfig.
- Consulta aos logs do Authorino.
- Validação dos endpoints OIDC e JWKS.

#### Resolução

Renovação dos tokens imediatamente antes da execução dos testes.

#### Lição aprendida

A presença dos claims corretos no JWT não significa que ele ainda esteja válido.

Não aumentar artificialmente a duração dos tokens apenas para facilitar os testes. Automatizar a obtenção de novos tokens.

---

### Incidente 02 — Diferença entre issuerUrl e issuer

Durante a investigação dos erros de autenticação, encontramos o seguinte aviso nos logs:

```text
JWT authentication does not verify the token issuer (iss) claim;
set issuer to enforce it, or verify it via an authorization rule
```

Na versão instalada do Authorino, o campo `issuerUrl` não realiza, por si só, a validação explícita do claim `iss`.

| Campo | Responsabilidade |
|---|---|
| issuerUrl | Descoberta da configuração OIDC e chaves públicas |
| issuer | Validação explícita do emissor |
| audiences | Validação do destinatário |

#### Resolução

Configurar explicitamente os três atributos.

```yaml
jwt:
  issuerUrl: https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io/realms/openbank
  issuer: https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io/realms/openbank
  audiences:
    - openbank-payments
```

#### Lição aprendida

A validação criptográfica de um JWT deve ser acompanhada da validação adequada dos atributos de segurança.

Não assumir que a descoberta OIDC implica automaticamente todos os controles desejados sobre os claims.

---

### Incidente 03 — AuthConfig Ready=False e HostsNotLinked

#### Sintoma

```yaml
conditions:
  - type: Available
    status: "False"
    reason: HostsNotLinked
  - type: Ready
    status: "False"
    reason: Reconciling
```

#### Causa raiz

Erro de sintaxe na expressão CEL.

Expressão incorreta:

```cel
has:(auth.identity.realm_access)
```

Expressão correta:

```cel
has(auth.identity.realm_access)
```

Também foi encontrada uma divergência no nome da role:

```text
payments-writter
```

O nome correto era:

```text
payments-writer
```

O primeiro erro impedia a compilação da expressão. O segundo poderia impedir a autorização da fintech mesmo após a correção sintática.

#### Resolução

Corrigir a AuthPolicy original e permitir que os controladores reconciliem novamente a AuthConfig.

A recuperação foi confirmada posteriormente por:

```text
AuthPolicy Accepted=True
AuthPolicy Enforced=True
AuthConfig Ready=True
```

Não foi necessário reiniciar o Authorino nem reinstalar operadores.

#### Lição aprendida

A validação estrutural de um recurso Kubernetes não garante que as expressões utilizadas internamente pelos controladores sejam válidas.

```mermaid
flowchart TD
    K[Kubernetes API Server] --> Q[Kuadrant Operator]
    Q --> A[Authorino AuthConfig]
    A --> C[CEL Compilation]
    C --> D[Data Plane Enforcement]
```

Devemos verificar todas as camadas antes de concluir que uma política está funcional.

A recuperação também demonstrou que o status de uma AuthConfig pode permanecer temporariamente desatualizado durante o processo de reconciliação.

Não foi comprovada a existência de um bug do produto.

---

### Runbook de Troubleshooting

Inspecionar a política original:

```bash
oc get authpolicy payments-auth \
  -n openbank-core -o yaml
```

Inspecionar as configurações geradas:

```bash
oc get authconfigs.authorino.kuadrant.io -A \
  -o json | jq '
  .items[] |
  select(.spec | tostring | contains("keycloak-jwt")) |
  {
    name: .metadata.name,
    authentication: .spec.authentication,
    authorization: .spec.authorization,
    conditions: .status.conditions,
    summary: .status.summary
  }'
```

Consultar os logs:

```bash
oc logs -n kuadrant-system \
  -l authorino-resource=authorino \
  --all-containers=true \
  --since=20m \
  --tail=300
```

Validar OIDC Discovery a partir do cluster:

```bash
oc exec -n openbank-partners openbank-client -- \
  curl -fsS --max-time 15 \
  "${KC_ISSUER}/.well-known/openid-configuration"
```

Validar JWKS:

```bash
oc exec -n openbank-partners openbank-client -- \
  curl -fsS --max-time 15 \
  "${KC_ISSUER}/protocol/openid-connect/certs"
```

Ambos os endpoints responderam HTTP 200 durante o laboratório.

O certificado TLS da Route do Keycloak foi validado corretamente pelo pod cliente, sem necessidade de desabilitar a verificação TLS.

### Referência rápida de diagnóstico

| Sintoma | Investigar |
|---|---|
| HTTP 401 | Credencial ausente, inválida, expirada ou incompatível |
| HTTP 403 | Identidade autenticada sem autorização |
| HTTP 429 | Rate limiting |
| AuthConfig Ready=False | Reconciliação, indexação de hosts ou configuração inválida |
| InvalidCelExpression | Sintaxe, tipos ou contexto da expressão CEL |
| HostsNotLinked | Estado da configuração e indexação interna |
| x509 errors | Confiança TLS |
| Failed JWKS retrieval | DNS, conectividade, TLS ou disponibilidade do IdP |

---

## LAB 05.19 — API Product with OIDC Discovery

### Objetivo

Publicar uma API protegida por JWT no Developer Portal e demonstrar a descoberta automática das informações do Identity Provider.

### Modelo de governança

Diferentemente dos produtos protegidos por API Keys, o Developer Portal não realiza o provisionamento de credenciais OAuth2.

A responsabilidade pela emissão de tokens e administração das identidades pertence ao Keycloak.

O Connectivity Link realiza a descoberta das informações de autenticação e aplica as políticas de acesso no Gateway.

### Publicação

| Campo | Configuração |
|---|---|
| Display Name | OpenBank Payments API |
| Namespace | openbank-core |
| Version | 1.0.0 |
| HTTPRoute | payments |
| AuthPolicy | payments-auth |
| Authentication | OAuth2/JWT |
| Identity Provider | Red Hat Build of Keycloak |
| Authorization | CEL / Realm Roles |

### Descoberta automática

```bash
PAYMENTS_PRODUCT=$(oc get apiproducts \
  -n openbank-core -o json | jq -r '
    .items[] |
    select(.spec.targetRef.name == "payments") |
    .metadata.name
  ')
```

```bash
oc get apiproduct "$PAYMENTS_PRODUCT" \
  -n openbank-core -o json | jq '.status'
```

Resultado observado:

```yaml
conditions:
  - type: PlanPolicyDiscovered
    status: "False"
    reason: NotFound

  - type: AuthPolicyDiscovered
    status: "True"
    reason: Found

  - type: OIDCDiscovered
    status: "True"
    reason: Discovered

  - type: Ready
    status: "True"
    reason: HTTPRouteAccepted

oidcDiscovery:
  tokenEndpoint: https://keycloak-rhbk.apps.cluster-mbh58.dyn.redhatworkshops.io/realms/openbank/protocol/openid-connect/token
```

A ausência de PlanPolicy era esperada.

### Consumo utilizando o endpoint descoberto

```bash
DISCOVERED_TOKEN_ENDPOINT=$(oc get apiproduct \
  "$PAYMENTS_PRODUCT" \
  -n openbank-core \
  -o jsonpath='{.status.oidcDiscovery.tokenEndpoint}')
```

```bash
TOKEN_DISCOVERED=$(curl -fsS \
  -X POST "$DISCOVERED_TOKEN_ENDPOINT" \
  --data-urlencode 'grant_type=client_credentials' \
  --data-urlencode 'client_id=fintech-payments' \
  --data-urlencode "client_secret=${KC_SECRET_FINTECH}" \
  | jq -er '.access_token')
```

```bash
test_payment "Token from discovered OIDC endpoint" \
  "$TOKEN_DISCOVERED"
```

Resultado obtido:

```text
Token from discovered OIDC endpoint    HTTP 200
```

### Descobertas importantes

O `discoveredAuthScheme` do APIProduct apresentou a configuração de autenticação JWT e a regra de autorização CEL.

Entretanto, não apresentou os campos `issuer` e `audiences` existentes na AuthPolicy efetiva.

Isso demonstra que os metadados descobertos pelo catálogo não devem ser considerados uma representação completa de todos os controles de segurança aplicados no Data Plane.

Também não foi observada a condição `OpenAPISpecReady`. A configuração e descoberta da documentação OpenAPI da Payments API deverão ser verificadas posteriormente.

**Resultado: PASS — Descoberta OIDC e consumo utilizando o Token Endpoint descoberto.**

---

## Arquitetura consolidada do Módulo 05

```mermaid
flowchart TB
    subgraph Consumers
        U1[API Consumers]
        U2[OAuth2 Applications]
    end

    subgraph Management Plane
        DP[Developer Portal]
        DC[Developer Portal Controller]
        KC[Red Hat Build of Keycloak]
        DP --> DC
        DC -.->|OIDC Discovery| KC
    end

    U1 --> DP
    U2 --> KC

    subgraph Enforcement Plane
        GW[OpenBank Gateway]
        AU[Authorino]
        LI[Limitador]
        ES[Enforcement Secrets]

        GW <-->|Authentication and Authorization| AU
        GW <-->|Rate Limiting| LI
        AU --> ES
        AU -.->|JWKS| KC
    end

    DC --> ES

    U1 -->|API Key| GW
    U2 -->|JWT| GW

    subgraph OpenBank APIs
        C[Customers API]
        A[Accounts API]
        P[Payments API]
        F[Fraud Detection API]

        P --> F
    end

    GW --> C
    GW --> A
    GW --> P
```

### API Management Portfolio

| Produto | Customers | Accounts | Payments |
|---|---|---|---|
| Autenticação | API Key | API Key | JWT |
| Emissor da credencial | Developer Portal | Developer Portal | Keycloak |
| Aprovação | Manual | Automática | Externa ao RHCL |
| Planos | Bronze/Silver/Gold | Standard | Não configurado |
| Rate Limiting | Por plano e experimento individual | Por plano | Backlog |
| Autorização | API Key válida | API Key válida | CEL / Roles |
| Isolamento | Validado | Validado | Validado |
| OIDC Discovery | N/A | N/A | Validado |

### Manifestos utilizados ou preparados

```text
manifests/
├── api-management/
│   ├── customers-documentation.yaml
│   ├── accounts-documentation.yaml
│   ├── accounts-product.yaml
│   └── payments-documentation.yaml
├── policies/
│   ├── customers-auth.yaml
│   ├── accounts-auth.yaml
│   ├── accounts-plans.yaml
│   ├── payments-auth.yaml
│   └── payments-authorization-patch.yaml
└── experiments/
    ├── customers-individual-route.yaml
    ├── customers-individual-auth.yaml
    └── customers-individual-limits.yaml
```

A estrutura representa os manifestos utilizados ou propostos durante os exercícios. A existência e atualização de todos os arquivos locais devem ser verificadas antes de um deployment automatizado.

### Exportação da AuthPolicy definitiva

Como a Payments AuthPolicy foi modificada durante o treinamento, exportar o estado consolidado antes de utilizar GitOps.

```bash
oc get authpolicy payments-auth \
  -n openbank-core -o json \
  | jq '{
      apiVersion,
      kind,
      metadata: {
        name: .metadata.name,
        namespace: .metadata.namespace
      },
      spec
    }' > manifests/policies/payments-auth.json
```

Não reaplicar indiscriminadamente manifestos antigos, patches ou políticas experimentais.

---

## Conclusões do Módulo 05

O Red Hat Connectivity Link demonstrou a capacidade de estabelecer uma plataforma compartilhada de API Management com diferentes mecanismos de autenticação, autorização e governança.

Principais capacidades exploradas:

- Publicação e descoberta de API Products.
- Catálogo de APIs e documentação OpenAPI.
- Segregação de responsabilidades entre API Owners e API Consumers.
- Aprovação manual e automática.
- Provisionamento de API Keys.
- Rejeição e revogação de credenciais.
- Isolamento entre API Products.
- Planos de consumo.
- Franquias compartilhadas por tier.
- Contadores individuais através de RateLimitPolicy personalizada.
- Integração com Red Hat Build of Keycloak.
- OAuth2 Client Credentials Flow.
- Autenticação JWT.
- Autorização baseada em roles.
- Expressões CEL.
- Descoberta automática OIDC.
- Troubleshooting de políticas e reconciliação.

### Considerações de arquitetura e suporte

A PlanPolicy do RHCL 1.5 é uma funcionalidade Technology Preview.

Seus limites são aplicados no nível do tier, não individualmente por assinante.

Os experimentos com RateLimitPolicy demonstraram uma alternativa técnica para individualização de franquias. Entretanto, o endpoint `/individual/customers` é uma rota experimental que reutiliza as credenciais do produto Customers sem estar diretamente associado ao APIProduct original.

Essa arquitetura deve ser avaliada cuidadosamente antes de uma adoção em produção, pois representa um caminho alternativo de consumo e não uma extensão nativa das franquias do Developer Portal.

As políticas aplicadas no Gateway também não protegem automaticamente acessos diretos aos serviços internos. O controle de bypass será tratado no módulo de segurança.

### Evidências de aceite

| Exercício | Evidência | Status |
|---|---|---|
| Franquias individuais | Confirmação funcional | PASS |
| Aprovação automática | Enforcement Secret e acesso HTTP 200 | PASS |
| Isolamento de API Products | 7/7 testes HTTP | PASS |
| Accounts Standard | 30 HTTP 200 e 10 HTTP 429 | PASS |
| Rejeição de solicitação | Confirmação funcional | PASS |
| Revogação Silver 03 | Confirmação funcional | PASS |
| JWT e CEL Authorization | 7/7 testes HTTP | PASS |
| OIDC Discovery | OIDCDiscovered=True | PASS |
| Consumo via endpoint descoberto | HTTP 200 | PASS |

Nos casos de franquias individuais, rejeição e revogação, a evidência registrada corresponde à confirmação do executor do laboratório, sem a transcrição completa dos respectivos resultados.

---

## Backlog — Exercícios complementares

Os exercícios abaixo não são pré-requisitos para avançar no treinamento.

| Exercício | Destino |
|---|---|
| Rate limiting individual baseado no claim azp | Laboratório opcional |
| Persistência da franquia após renovação JWT | Laboratório opcional |
| Expiração automática de API Keys | Laboratório opcional |
| Teste isolado de audience incorreta | Segurança |
| Teste isolado de issuer incorreto | Segurança |
| Identity Propagation | Módulo 10 |
| Integração com Red Hat Developer Hub | Laboratório bônus |
| Verificação OpenAPISpecReady da Payments API | Revisão do catálogo |
| Keycloak ServiceMonitor | Módulo 11 |

## Referências

Documentação Red Hat Connectivity Link 1.5:

- Develop APIs with the web console
- Administer
- Secure traffic
- Troubleshoot
- Reference

## Status final

**Módulo 05 — API Management: conteúdo principal concluído.**

Próximo módulo: **06 — Gateway Governance and Policy Hierarchy.**

---