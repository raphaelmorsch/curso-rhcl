# Módulo 00 — Preparação do laboratório

[Índice](../../README.md) · [Próximo: fundamentos](../01-fundamentos/README.md)

## Objetivo e cenário

Preparar as APIs antes de introduzir o Gateway. A validação direta dos Services cria uma referência: se um teste falhar depois, poderemos separar problema da aplicação de problema de exposição ou política.

Pré-requisitos: cluster de laboratório, usuário administrador, ferramentas e variáveis do [README geral](../../README.md). Execute os comandos em `openbank-lab/`.

## 1. Conferir a plataforma e o RHCL

```bash
oc get clusterversion
oc version
oc get csv -n kuadrant-system
oc get subscription rhcl-operator -n kuadrant-system -o yaml
oc get gatewayclass openshift-default
oc api-resources --api-group=kuadrant.io
oc api-resources --api-group=devportal.kuadrant.io
oc api-resources --api-group=extensions.kuadrant.io
```

Se RHCL ainda não estiver instalado, use o catálogo de operadores do console: selecione Red Hat Connectivity Link, confirme a versão 1.5 e o canal correspondente disponível no catálogo (a execução de referência usa `stable-1.5`), instale em `kuadrant-system` e crie a instância Kuadrant pelo formulário do operador. Não atualize operadores de um cluster compartilhado sem alinhar a atividade com seu administrador.

A configuração do controlador Gateway depende da plataforma. Neste curso, `openshift-default` deve existir e estar aceito antes de continuar. Não crie uma GatewayClass com um controlador arbitrário para contornar sua ausência.

```bash
oc get kuadrant kuadrant -n kuadrant-system -o json | jq '.status.conditions'
oc get deployments -n kuadrant-system
oc get clusteroperator image-registry
oc get pods -n openshift-image-registry
oc get console.operator.openshift.io cluster -o jsonpath='{.spec.plugins}{"\n"}'
```

Espere Kuadrant `Ready=True`, deployments disponíveis e registry `Available=True`, sem degradação. O plugin `kuadrant-console-plugin` deve estar habilitado para o módulo 05. Ausência de APIProducts antes da publicação é normal; ausência da CRD impede o exercício.

## 2. Criar os namespaces

```bash
for ns in openbank-core openbank-partners openbank-gateway openbank-mcp openbank-observability; do
  oc create namespace "$ns" --dry-run=client -o yaml | oc apply -f -
done
oc label namespace openbank-core openbank-partners \
  openbank.io/gateway-access=enabled --overwrite
```

O label autoriza a associação de HTTPRoutes desses namespaces ao listener. Ele não concede permissões Kubernetes nem autentica consumidores.

## 3. Adaptar os domínios da cópia local

Os arquivos originais usam `apps.cluster-mbh58.dyn.redhatworkshops.io`. O bloco abaixo altera apenas os arquivos de texto do laboratório que carregam esse domínio. Requer `python3`; confira o diff antes de aplicar os manifests.

```bash
python3 - <<'PY'
import os
from pathlib import Path
old = 'apps.cluster-mbh58.dyn.redhatworkshops.io'
new = os.environ['APPS_DOMAIN']
for root in ('manifests', 'scripts'):
    for p in Path(root).rglob('*'):
        if p.is_file() and p.suffix in ('.yaml', '.json', '.sh'):
            text = p.read_text()
            if old in text:
                p.write_text(text.replace(old, new))
PY
git diff -- manifests scripts
```

Essa substituição mantém os prefixos dos hosts. A Route externa ainda tem o prefixo `api-openbank-public`; o módulo 03 fornece uma Route com o hostname correto e o Service descoberto no cluster.

## 4. Construir a imagem

```bash
oc apply -f manifests/build.yaml
oc start-build openbank-api -n openbank-core \
  --from-dir=applications/openbank-api --follow --wait
oc get builds -n openbank-core
oc get istag openbank-api:1.0 -n openbank-core
oc policy add-role-to-user system:image-puller \
  system:serviceaccount:openbank-partners:default -n openbank-core
bash scripts/deploy-apps.sh
```

A imagem é construída uma vez e reutilizada por oito deployments. `API_TYPE` seleciona os endpoints e `API_VERSION` identifica a versão. A permissão de pull permite aos pods de parceiros consumir a imagem armazenada em `openbank-core`.

## 5. Criar o cliente e validar os Services

Use uma imagem de cliente aprovada no seu ambiente que contenha `curl`, `sh` e `sleep`. O exemplo usa UBI e depende de acesso ao registry.

```bash
oc run openbank-client -n openbank-partners \
  --image=registry.access.redhat.com/ubi9/ubi:latest \
  --restart=Never --command -- sleep infinity
oc wait pod/openbank-client -n openbank-partners \
  --for=condition=Ready --timeout=180s
oc exec -n openbank-partners openbank-client -- curl --version
bash scripts/validate-apps.sh
```

Se o pod já existir, reutilize-o após conferir a imagem e o estado. A evidência histórica apresenta **22 PASS e 0 FAIL**. O HTTP 500 de unstable é proposital e conta como sucesso do teste.

## Troubleshooting

| Sintoma | O que verificar |
| --- | --- |
| Build falha | `oc logs -n openbank-core build/<nome>`; acesso a registries e dependências Python |
| `ImagePullBackOff` em parceiros | ImageStreamTag, registry e binding de `system:image-puller` |
| Pod cliente não executa curl | Imagem escolhida, SCC e comando do container |
| Service sem resposta | `oc get endpointslices -n openbank-core`, probes e logs do deployment |
| CRDs de catálogo ausentes | Versão e estado do RHCL; não copie CRDs isoladas de outra versão |

## Exercício e conclusão

Explique por que um teste direto do Service não comprova a aplicação de uma AuthPolicy ligada ao Gateway.

- [ ] RHCL, GatewayClass e registry conferidos.
- [ ] Oito deployments disponíveis e cliente funcionando.
- [ ] Validação com 22 sucessos e nenhum erro.
- [ ] Domínio adaptado à cópia local.

Evidências: [ambiente](../../outputs/modulo-00-6), [implantação e validação](../../outputs/modulo-00-8).

[Índice](../../README.md) · [Próximo: fundamentos](../01-fundamentos/README.md)
