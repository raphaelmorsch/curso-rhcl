# Módulo 01 — Fundamentos, arquitetura e responsabilidades

[Anterior](../00-preparacao/README.md) · [Índice](../../README.md) · [Próximo](../02-gateway/README.md)

## Objetivo

Entender como as responsabilidades se distribuem antes de publicar a primeira API. Pré-requisito: APIs saudáveis no módulo 00. Este módulo consolida os conceitos e o RBAC encontrados nos registros dos módulos 00 e 03.

## Conceitos essenciais

| Recurso ou componente | Responsabilidade no laboratório |
| --- | --- |
| GatewayClass | Identifica o controlador que implementa os Gateways |
| Gateway | Define listeners e quais namespaces podem associar rotas |
| HTTPRoute | Seleciona host, caminho, método e backend de uma API |
| Service | Oferece um destino estável para os pods |
| Route OpenShift | Publica o Service do Gateway na borda HTTPS |
| AuthPolicy / Authorino | Configura e executa autenticação e autorização |
| PlanPolicy / Limitador | Define planos e aplica limites de consumo |
| APIProduct | Apresenta uma API no catálogo com contexto para consumidores |

Uma HTTPRoute em `openbank-core` aponta para um Gateway em `openbank-gateway`, mas seu backend permanece no namespace da própria rota. Essa associação depende de `allowedRoutes`. Já uma referência a backend em outro namespace exige mecanismos específicos como ReferenceGrant; os manifests deste curso não precisam disso.

## Separação de funções

| Persona | Ação | Escopo |
| --- | --- | --- |
| Administrador de plataforma | RHCL, Gateway e entrada externa | Plataforma / `openbank-gateway` |
| `user1`, proprietário | Rotas e produtos Core Banking; decisões de acesso | `openbank-core` |
| `user2`, consumidor | Solicita e usa credenciais | `openbank-partners` |

`user1` e `user2` são identidades do laboratório. Elas precisam existir no provedor de identidade e conseguir entrar no console. RoleBindings não criam usuários nem senhas.

## Prática: delegar gerenciamento das rotas

Como administrador, a partir de `openbank-lab/`:

```bash
oc apply -f manifests/roles/openbank-route-developer.yaml
oc create rolebinding openbank-route-developer \
  --role=openbank-route-developer --user=user1 -n openbank-core \
  --dry-run=client -o yaml | oc apply -f -
oc auth can-i create httproutes.gateway.networking.k8s.io \
  -n openbank-core --as=user1
oc auth can-i update gateways.gateway.networking.k8s.io \
  -n openbank-gateway --as=user1
oc auth can-i create httproutes.gateway.networking.k8s.io \
  -n openbank-partners --as=user1
```

Resultado esperado em um ambiente sem outras concessões: `yes`, `no`, `no`. A impersonação com `--as` exige permissão de administrador e não substitui o login real do usuário no console. O módulo 05 acrescentará as permissões de catálogo.

## Como diagnosticar

```bash
oc get rolebindings -n openbank-core
oc get role openbank-route-developer -n openbank-core -o yaml
oc auth can-i --list -n openbank-core --as=user1
```

Se um resultado negativo vier como `yes`, procure concessões adicionais ou grupos com privilégios. RBAC soma permissões; um RoleBinding restrito não remove uma autorização já recebida por outro caminho.

## Exercício e checklist

Descreva por que `allowedRoutes`, RBAC de HTTPRoute e autenticação do consumidor precisam ser verificados separadamente.

- [ ] Diferenciar Route OpenShift de HTTPRoute.
- [ ] Explicar GatewayClass, Gateway e Service.
- [ ] Demonstrar os três testes de permissão.
- [ ] Identificar quem publica e quem consome a API.

Evidência: [RBAC e exposição](../../outputs/modulo-03-1).

[Anterior](../00-preparacao/README.md) · [Índice](../../README.md) · [Próximo](../02-gateway/README.md)
