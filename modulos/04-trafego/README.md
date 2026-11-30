# Módulo 04 — Controle e evolução do tráfego

[Anterior](../03-exposicao/README.md) · [Índice](../../README.md) · [Próximo](../05-api-management/README.md)

## Objetivo

Evoluir contratos de exposição sem alterar o código dos backends: restringir métodos, padronizar headers, reescrever caminhos e experimentar versões. Pré-requisitos: módulo 03, variáveis do índice e manifests com domínio adaptado. Execute em `openbank-lab/` antes de habilitar autenticação.

## 1. Restringir pagamentos por método

```bash
oc apply -f manifests/httproutes/payments.yaml
curl -i "${BASE_URL}/payments"
curl -i -X POST "${BASE_URL}/payments" \
  -H 'Content-Type: application/json' \
  -d '{"account_id":"A001","amount":100}'
```

A rota exige POST: GET não corresponde e retorna 404; POST válido retorna 200. Sem o filtro de método, a aplicação receberia GET e responderia 405. Essa diferença ajuda a localizar a camada que recusou a requisição.

## 2. Padronizar headers para legacy

```bash
oc apply -f manifests/httproutes/legacy.yaml
curl -i "${BASE_URL}/legacy"
curl -sS "${BASE_URL}/legacy" -H 'X-Bank-Channel: fake-channel' | jq
```

O manifesto usa `RequestHeaderModifier.set`, fixando `X-Bank-Channel: connectivity-link`, e acrescenta `X-OpenBank-Gateway: managed` na resposta. Espere `channel=connectivity-link` mesmo quando o cliente tenta enviar outro valor. Um header fixado identifica o fluxo deste exercício; sozinho não prova identidade do consumidor.

## 3. Oferecer um caminho novo para o legado

```bash
oc apply -f manifests/experiments/legacy-rewrite.yaml
curl -sS "${BASE_URL}/banking/v1/legacy" | jq
```

A nova HTTPRoute combina um caminho exato e o reescreve para `/legacy`. Espere `request_path=/legacy`. A rota `legacy-rewrite` é independente da rota `legacy`: filtros de headers de uma não são herdados pela outra. O parâmetro `channel` pode continuar `unknown` nesse caminho.

## 4. Preparar a versão 2 e salvar o estado atual

```bash
oc get httproute customers -n openbank-core -o json \
  | jq '{apiVersion,kind,metadata:{name:.metadata.name,namespace:.metadata.namespace,labels:.metadata.labels},spec}' \
  > /tmp/openbank-customers-before-experiments.json
oc apply -f manifests/experiments/customers-v2.yaml
oc rollout status deployment/customers-api-v2 -n openbank-core --timeout=180s
oc apply -f manifests/experiments/customers-header-routing.yaml
oc get httproute customers -n openbank-core -o json | jq '.status.parents'
curl -sS -D - -o /dev/null "${BASE_URL}/customers"
curl -sS -D - -o /dev/null "${BASE_URL}/customers" -H 'X-API-Version: v2'
```

Espere `X-API-Version: 1.0.0` sem o header e `2.0.0` com `X-API-Version: v2`. O backend v2 usa a mesma imagem e muda a variável de ambiente; os dados retornados continuam iguais. Por isso, confira o header da resposta em vez de inferir a versão pelo JSON.

## 5. Distribuir tráfego com canário

```bash
oc apply -f manifests/experiments/customers-canary.yaml
oc get httproute customers -n openbank-core -o json | jq '.status.parents'
for i in $(seq 1 100); do
  curl -sS -D - -o /dev/null "${BASE_URL}/customers" \
    | tr -d '\r' | awk 'tolower($1)=="x-api-version:" {print $2}'
done | sort | uniq -c
```

Os pesos são 90 para v1 e 10 para v2. A distribuição de uma amostra não precisa ser exatamente 90/10. Verifique as duas versões, as condições da rota e repita com mais requisições se a amostra for inconclusiva. Não reutilize cookies de afinidade durante a medição.

Os experimentos de header e canário substituem a mesma HTTPRoute `customers`; aplicá-los sequencialmente não combina os dois comportamentos.

## 6. Restaurar antes do próximo módulo

```bash
oc apply -f /tmp/openbank-customers-before-experiments.json
oc get httproute customers -n openbank-core -o json | jq '.spec.rules,.status.parents'
curl -sS -D - -o /dev/null "${BASE_URL}/customers"
oc delete -f manifests/experiments/customers-v2.yaml
oc delete -f manifests/experiments/legacy-rewrite.yaml
```

Espere somente v1 em customers após a reconciliação. Se o arquivo temporário se perder, `manifests/httproutes/customers.yaml` restaura a configuração base do repositório, mas não eventuais personalizações anteriores.

## 7. Investigar uma falha controlada

```bash
curl -i "${BASE_URL}/unstable?status=500"
curl -i "${BASE_URL}/unstable?delay=2"
oc logs deployment/unstable-api -n openbank-core --tail=30
```

O primeiro teste deve retornar 500 gerado pela aplicação; o segundo simula atraso. Esses resultados não demonstram retry, circuit breaking ou timeout configurado no Gateway. Logs JSON incluem serviço, versão, caminho, status e duração.

## Troubleshooting, exercício e conclusão

Se v2 nunca responder, confira rollout, Service e o header de seleção. Se o canário não aparecer, confira se a última configuração aplicada ainda é a de pesos. Se as mudanças não refletirem imediatamente, verifique `observedGeneration` e os status antes de repetir os testes.

Exercício: explique quando um 404 indica ausência de match e quando pode ser um recurso inexistente na aplicação. Use headers e logs como evidência.

- [ ] POST e GET diferenciados na camada de roteamento.
- [ ] Header enviado pelo consumidor sobrescrito em legacy.
- [ ] Rewrite mantém o contrato esperado pelo backend.
- [ ] Header seleciona v2 e canário distribui tráfego.
- [ ] Estado base restaurado e falha controlada identificada.

Evidências: [métodos](../../outputs/modulo-04-1), [headers](../../outputs/modulo-04-2), [seleção por header](../../outputs/modulo-04-5), [canário](../../outputs/modulo-04-6).

[Anterior](../03-exposicao/README.md) · [Índice](../../README.md) · [Próximo](../05-api-management/README.md)
