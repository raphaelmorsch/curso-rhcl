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