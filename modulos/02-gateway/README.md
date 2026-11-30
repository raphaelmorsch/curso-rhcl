# Módulo 02 — Gateway compartilhado e primeira API

[Anterior](../01-fundamentos/README.md) · [Índice](../../README.md) · [Próximo](../03-exposicao/README.md)

## Objetivo

Publicar customers por um Gateway e comprovar o papel do hostname no roteamento. Pré-requisitos: módulos anteriores, variáveis do índice e domínio adaptado nos manifests. Comandos a partir de `openbank-lab/`.

## 1. Inspecionar e criar

```bash
oc get gatewayclass "$GATEWAY_CLASS" -o yaml
oc get namespaces openbank-core openbank-partners --show-labels
oc apply -f manifests/gateways/openbank-gateway.yaml
oc wait gateway.gateway.networking.k8s.io/openbank-gateway \
  -n openbank-gateway --for=condition=Programmed --timeout=180s
oc apply -f manifests/httproutes/customers.yaml
oc get gateway openbank-gateway -n openbank-gateway -o json \
  | jq '.status.listeners'
oc get httproute customers -n openbank-core -o json \
  | jq '{generation: .metadata.generation, parents: .status.parents}'
```

O Gateway utiliza listener HTTP na porta 80 e aceita rotas de namespaces com `openbank.io/gateway-access=enabled`. A rota customers combina o hostname com `/customers` e encaminha para `customers-api:8080`. Não é necessário publicar diretamente o Service da API.

Verifique `Accepted=True` e `ResolvedRefs=True` na rota, com geração observada atual. Se o Gateway estiver programado, mas a rota não estiver aceita, o tráfego ainda pode falhar.

## 2. Descobrir o Service e testar sem exposição pública

```bash
oc get svc -n "$GATEWAY_NS" \
  -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME"
export GW_SVC=$(oc get svc -n "$GATEWAY_NS" \
  -l gateway.networking.k8s.io/gateway-name="$GATEWAY_NAME" \
  -o jsonpath='{.items[0].metadata.name}')
oc get svc "$GW_SVC" -n "$GATEWAY_NS" -o json | jq '.spec.ports'
oc port-forward -n "$GATEWAY_NS" svc/"$GW_SVC" 18080:80
```

Mantenha esse terminal aberto. Em outro, refaça `GATEWAY_HOST` e execute:

```bash
curl -i -H "Host: ${GATEWAY_HOST}" http://127.0.0.1:18080/customers
curl -sS -H "Host: ${GATEWAY_HOST}" http://127.0.0.1:18080/customers/C001 | jq
curl -i -H 'Host: invalid.openbank.example' http://127.0.0.1:18080/customers
curl -i -H "Host: ${GATEWAY_HOST}" http://127.0.0.1:18080/accounts
```

| Teste | Resultado nesta etapa |
| --- | --- |
| Host correto + `/customers` | 200 e lista de clientes |
| Host correto + `/customers/C001` | 200 e cliente Maria Silva |
| Host incorreto | 404 do roteamento |
| `/accounts` antes do módulo 03 | 404, pois a rota ainda não foi aplicada |

Os headers `X-API-Version` e `X-Backend` ajudam a identificar a aplicação que respondeu. Se você já executou módulos posteriores, autenticação ou outras rotas podem mudar esses resultados.

## Troubleshooting

| Condição ou sintoma | Investigação |
| --- | --- |
| `NotAllowedByListeners` | Label do namespace e seletor de `allowedRoutes` |
| `BackendNotFound` | Nome, namespace e porta do Service |
| 404 com backend saudável | Host, caminho e associação ao listener `http` |
| Service do Gateway ausente | Condições da GatewayClass, Gateway e controlador |

## Exercício e conclusão

Compare uma chamada direta ao Service de customers com uma chamada ao Gateway usando Host inválido. Explique por que só a segunda depende da HTTPRoute.

- [ ] Gateway programado e rota aceita.
- [ ] Chamada válida retorna 200.
- [ ] Host incorreto retorna 404.
- [ ] Service e porta do Gateway identificados.

Encerre o port-forward com Ctrl+C. Evidências: [Gateway e teste local](../../outputs/modulo-02-4), [rota customers](../../outputs/modulo-02-5).

[Anterior](../01-fundamentos/README.md) · [Índice](../../README.md) · [Próximo](../03-exposicao/README.md)
