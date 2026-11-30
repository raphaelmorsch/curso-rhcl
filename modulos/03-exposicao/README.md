# Módulo 03 — Exposição HTTPS e isolamento entre equipes

[Anterior](../02-gateway/README.md) · [Índice](../../README.md) · [Próximo](../04-trafego/README.md)

## Objetivo

Disponibilizar as APIs pelo domínio do cluster e validar a separação entre backends internos e APIs publicadas. Pré-requisitos: Gateway e customers funcionando; variáveis do índice. Execute em `openbank-lab/`.

## 1. Criar uma entrada coerente com o hostname

O arquivo original `manifests/exposure/openbank-external.yaml` usa `api-openbank-public`, enquanto o Gateway e as HTTPRoutes usam `api-openbank`. Sem alinhar esses nomes, a requisição pode chegar ao Gateway e não encontrar uma rota. Gere a configuração abaixo com o mesmo host em todas as camadas:

```bash
export GW_SVC=$(oc get svc -n "$GATEWAY_NS" \
  -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME" \
  -o jsonpath='{.items[0].metadata.name}')
export GW_PORT_NAME=$(oc get svc "$GW_SVC" -n "$GATEWAY_NS" -o json \
  | jq -r '.spec.ports[] | select(.port == 80) | .name')
cat > manifests/exposure/openbank-external.yaml <<YAML
apiVersion: route.openshift.io/v1
kind: Route
metadata:
  name: openbank-public
  namespace: ${GATEWAY_NS}
spec:
  host: ${GATEWAY_HOST}
  to:
    kind: Service
    name: ${GW_SVC}
  port:
    targetPort: ${GW_PORT_NAME}
  tls:
    termination: edge
    insecureEdgeTerminationPolicy: Redirect
YAML
oc apply -f manifests/exposure/openbank-external.yaml
oc get route openbank-public -n "$GATEWAY_NS" -o json | jq '.status.ingress'
curl -i "${BASE_URL}/customers"
```

Espere `Admitted=True` e HTTP 200. O certificado precisa ser confiável no cliente; configure a CA se necessário. A terminação edge protege cliente → router; o listener Gateway continua HTTP.

## 2. Publicar as demais APIs

Confira que o módulo 00 adaptou o hostname também em `scripts/deploy-routes.sh`. O script gera seis HTTPRoutes e não cria customers nem fraud.

```bash
bash scripts/deploy-routes.sh
# O manifesto de payments restringe explicitamente o método a POST.
oc apply -f manifests/httproutes/payments.yaml
oc get httproute -n openbank-core
oc get httproute -n openbank-partners
oc get gateway openbank-gateway -n openbank-gateway -o json \
  | jq '.status.listeners[] | {name, attachedRoutes, conditions}'
for api in customers accounts legacy unstable exchange premium; do
  printf '%-12s ' "$api"
  curl -sS -o /dev/null -w '%{http_code}\n' "${BASE_URL}/${api}"
done
curl -i "${BASE_URL}/fraud"
curl -i -X POST "${BASE_URL}/payments" \
  -H 'Content-Type: application/json' \
  -d '{"account_id":"A001","amount":100,"currency":"BRL"}'
```

Antes dos experimentos e da documentação, espere sete rotas associadas, seis GETs com HTTP 200, `/fraud` com 404 por ausência de rota e o pagamento com HTTP 200. Fraud participa da chamada interna de payments, mesmo sem rota pública. A ausência de HTTPRoute não bloqueia acesso interno ao Service; NetworkPolicy não é configurada aqui.

## 3. Testar namespace não autorizado

Crie um namespace temporário e uma rota deliberadamente sem backend. Há duas falhas independentes: o namespace não tem o label permitido e o Service não existe.

```bash
oc create namespace openbank-unauthorized
cat <<YAML | oc apply -f -
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: unauthorized-test
  namespace: openbank-unauthorized
spec:
  parentRefs:
    - name: openbank-gateway
      namespace: openbank-gateway
      sectionName: http
  hostnames: ["${GATEWAY_HOST}"]
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /unauthorized
      backendRefs:
        - name: nonexistent-service
          port: 8080
YAML
oc get httproute unauthorized-test -n openbank-unauthorized \
  -o json | jq '.status.parents'
```

Espere `Accepted=False`, motivo `NotAllowedByListeners`, e `ResolvedRefs=False`, motivo `BackendNotFound`. Adicionar o label corrigiria apenas a primeira causa. Depois de registrar o resultado, remova o recurso temporário:

```bash
oc delete httproute unauthorized-test -n openbank-unauthorized
oc delete namespace openbank-unauthorized
```

## Troubleshooting e exercício

Se o port-forward funciona e o HTTPS falha, verifique DNS, certificado, admissão da Route e Service/porta de destino. Se a borda responde 404, confira o Host preservado e os hostnames do Gateway e das rotas. Não misture cabeçalhos de `curl -i` com `jq`: use `curl -sS` para processar somente o JSON.

Explique como publicar payments sem publicar fraud. Depois, teste um pagamento acima de 10.000: o código da aplicação prevê rejeição HTTP 422 pela análise de fraude.

- [ ] HTTPS funciona com hostname consistente.
- [ ] Sete rotas associadas antes dos experimentos.
- [ ] Payments chama fraud internamente.
- [ ] Namespace sem autorização não associa a rota.

Evidência: [exposição e testes](../../outputs/modulo-03-1).

[Anterior](../02-gateway/README.md) · [Índice](../../README.md) · [Próximo](../04-trafego/README.md)
