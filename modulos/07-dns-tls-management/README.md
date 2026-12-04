# Module 07 — DNS and TLS Management

## 1. Overview

Este módulo explora as capacidades de gerenciamento automatizado de DNS e certificados TLS do Red Hat Connectivity Link 1.5.0.

O objetivo é compreender como uma plataforma de conectividade pode administrar declarativamente os endpoints das aplicações, reduzindo a dependência de configurações manuais de DNS e certificados digitais.

### Learning Objectives

- Compreender DNSPolicy e TLSPolicy.
- Automatizar a emissão de certificados digitais.
- Integrar Connectivity Link com cert-manager e ACME.
- Configurar HTTPS Listeners utilizando Gateway API.
- Expor Gateways através de OpenShift Routes com TLS Passthrough.
- Implantar CoreDNS com o plugin Kuadrant.
- Compreender os recursos DNSRecord.
- Validar a publicação automatizada de registros CNAME.
- Validar o ciclo de vida dos registros DNS.
- Investigar problemas relacionados a wildcard DNS e ACME DNS-01.
- Diferenciar resolução DNS de conectividade de rede.

---

## 2. Environment

| Component | Configuration |
|---|---|
| Cluster Context | openbank-primary |
| OpenShift | 4.20.46 |
| Kubernetes | 1.33.13 |
| Red Hat Connectivity Link | 1.5.0 |
| cert-manager Operator | 1.21.0 |
| CoreDNS | 1.14.7 |
| Kuadrant CoreDNS Plugin | 0.18.0 |
| GatewayClass | openshift-default |
| Infrastructure | BareMetal |
| Topology | HighlyAvailable |
| Control Plane Nodes | 3 |
| Worker Nodes | 3 |
| API Backend | OpenBank Legacy API |
| Gateway Namespace | openbank-gateway |
| Application Namespace | openbank-core |
| CoreDNS Namespace | kuadrant-coredns |

### Cluster Endpoint

```text
https://api.cluster-mbh58.dyn.redhatworkshops.io:6443
```

### Additional Cluster

Durante o planejamento deste módulo, foi disponibilizado um segundo cluster.

| Component | Configuration |
|---|---|
| Context | openbank-secondary |
| OpenShift | 4.22.22 |
| RHCL | 1.5.0 |
| RHBK Operator | 26.4.18-opr.2 |
| Topology | SingleReplica |

O segundo cluster não foi utilizado nos testes funcionais deste módulo. Ele será utilizado posteriormente nos exercícios de conectividade com APIs remotas, MCP Gateway e Multicluster Disaster Recovery.

---

## 3. Architecture

### 3.1 TLS Architecture

```mermaid
flowchart TD
    CLIENT[External API Consumer]
    PUBLIC[RHDP Public Endpoint]

    subgraph OCP[OpenShift Primary]
        ROUTER[OpenShift Ingress Router]
        GW[RHCL Gateway - openbank-tls]
        ROUTE[HTTPRoute - legacy-tls]
        API[Legacy API]

        POLICY[TLSPolicy]
        CERT[Certificate]
        CM[cert-manager]
        SECRET[TLS Secret]
    end

    ACME[ACME Bifrost]
    CA[Google Trust Services]

    CLIENT -->|HTTPS| PUBLIC
    PUBLIC -->|TCP 443| ROUTER
    ROUTER -->|TLS Passthrough| GW
    GW --> ROUTE
    ROUTE -->|HTTP 8080| API

    POLICY -.-> GW
    POLICY --> CERT
    CERT --> CM
    CM --> ACME
    ACME --> CA
    CM --> SECRET
    SECRET -.-> GW
```

### 3.2 DNS Architecture

```mermaid
flowchart TD
    CLIENT[Mac - DNS Client]

    subgraph OCP[OpenShift Primary]
        COREDNS[CoreDNS + Kuadrant Plugin]
        AUTH[Authoritative DNSRecord]
        ENDPOINT[Endpoint DNSRecord]
        DNSOP[DNS Operator]
        KUADRANT[Kuadrant Operator]
        POLICY[DNSPolicy]
        GW[Gateway - openbank-dns]
        ROUTE[HTTPRoute - legacy-dns]
        API[Legacy API]
        PROVIDER[CoreDNS Provider Secret]
    end

    CLIENT -->|TCP Port Forward 1053| COREDNS
    CLIENT -->|HTTP Port Forward 8080| GW

    POLICY --> KUADRANT
    GW -.-> KUADRANT
    KUADRANT --> ENDPOINT
    ENDPOINT --> DNSOP
    PROVIDER -.-> DNSOP
    DNSOP --> AUTH
    AUTH -.-> COREDNS

    GW --> ROUTE
    ROUTE --> API
```

Os fluxos DNS e HTTP foram validados separadamente através de port-forward. Não foi configurada delegação DNS pública para o CoreDNS.

---

## 4. Repository Structure

```text
openbank-lab/
└── manifests/
    ├── tls/
    │   ├── gateway.yaml
    │   ├── route.yaml
    │   ├── tls-policy.yaml
    │   └── openshift-route.yaml
    └── dns/
        ├── coredns-manifests.yaml
        ├── coredns-lab.yaml
        ├── coredns-config.yaml
        ├── provider.yaml
        ├── gateway.yaml
        ├── route.yaml
        └── dns-policy.yaml
```

---

# LAB 07.01 — Automated TLS Management

## 5. TLS Fundamentals

TLS fornece mecanismos para:

- Confidencialidade das comunicações.
- Integridade dos dados transmitidos.
- Autenticação criptográfica do servidor.
- Proteção contra interceptação e adulteração do tráfego.

O Connectivity Link utiliza TLSPolicy em integração com cert-manager para automatizar o provisionamento de certificados associados aos listeners HTTPS dos Gateways.

### Responsibilities

| Component | Responsibility |
|---|---|
| Gateway | Define o endpoint HTTPS |
| TLSPolicy | Declara a configuração de emissão TLS |
| ClusterIssuer | Define a autoridade e o mecanismo de emissão |
| Certificate | Representa o certificado desejado |
| cert-manager | Gerencia emissão e renovação |
| TLS Secret | Armazena certificado e chave privada |
| OpenShift Router | Encaminha a conexão TLS |
| Gateway Controller | Configura o listener e o material criptográfico |

---

## 6. Environment Variables

```bash
export CTX_PRIMARY=openbank-primary

oc config use-context "$CTX_PRIMARY"

export RHDP_DOMAIN=cluster-mbh58.dyn.redhatworkshops.io

export TLS_HOST=api-openbank-tls.apps.${RHDP_DOMAIN}

export TLS_GATEWAY=openbank-tls

export TLS_SECRET=api-openbank-tls-tls

export TLS_ISSUER=acme-bifrost-production-ddns

mkdir -p manifests/tls
```

---

## 7. Validate DNS and Certificate Issuer

```bash
dig +short "$TLS_HOST" A
```

Initial observed result:

```text
148.62.104.11
```

Validate ClusterIssuers:

```bash
oc get clusterissuer
```

Validate existing certificates:

```bash
oc get certificates -A \
  -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,READY:.status.conditions[?(@.type=="Ready")].status,ISSUER:.spec.issuerRef.name,DNSNAMES:.spec.dnsNames'
```

Existing certificates confirmed:

- OpenShift API Server certificate.
- OpenShift Ingress wildcard certificate.
- ACME Bifrost webhook certificate.

The existing ACME ClusterIssuer was reused without modifying its configuration or credentials.

---

## 8. Create HTTPS Gateway

File: `manifests/tls/gateway.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: openbank-tls
  namespace: openbank-gateway
  annotations:
    networking.istio.io/service-type: ClusterIP
  labels:
    kuadrant.io/gateway: "true"
spec:
  gatewayClassName: openshift-default
  listeners:
    - name: https
      hostname: api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io
      port: 443
      protocol: HTTPS
      tls:
        mode: Terminate
        certificateRefs:
          - group: ""
            kind: Secret
            name: api-openbank-tls-tls
      allowedRoutes:
        namespaces:
          from: Selector
          selector:
            matchLabels:
              openbank.io/gateway-access: enabled
```

Apply:

```bash
oc apply -f manifests/tls/gateway.yaml
```

The manifest above contains the final corrected configuration, including the ClusterIP annotation discovered during troubleshooting.

Before certificate issuance, the HTTPS listener reported:

```text
Programmed=False
ResolvedRefs=False
Reason=InvalidCertificateRef
```

This was expected because the referenced TLS Secret did not exist.

---

## 9. Create HTTPRoute

File: `manifests/tls/route.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: legacy-tls
  namespace: openbank-core
  labels:
    app: legacy-api
    app.kubernetes.io/part-of: openbank
spec:
  parentRefs:
    - name: openbank-tls
      namespace: openbank-gateway
      sectionName: https
  hostnames:
    - api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io
  rules:
    - matches:
        - path:
            type: Exact
            value: /legacy
      backendRefs:
        - name: legacy-api
          port: 8080
```

```bash
oc apply --dry-run=server --validate=strict \
  -f manifests/tls/route.yaml

oc apply -f manifests/tls/route.yaml
```

---

## 10. Create TLSPolicy

File: `manifests/tls/tls-policy.yaml`

```yaml
apiVersion: kuadrant.io/v1
kind: TLSPolicy
metadata:
  name: openbank-tls-policy
  namespace: openbank-gateway
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: openbank-tls
  issuerRef:
    group: cert-manager.io
    kind: ClusterIssuer
    name: acme-bifrost-production-ddns
```

```bash
oc apply -f manifests/tls/tls-policy.yaml
```

### Automated Certificate Workflow

```mermaid
sequenceDiagram
    participant Admin
    participant Kuadrant
    participant CertManager as cert-manager
    participant ACME
    participant DNS
    participant Gateway

    Admin->>Kuadrant: Create TLSPolicy
    Kuadrant->>CertManager: Create Certificate
    CertManager->>ACME: Request certificate
    ACME-->>CertManager: DNS-01 Challenge
    CertManager->>DNS: Present TXT record
    ACME->>DNS: Validate ownership
    ACME-->>CertManager: Issue certificate
    CertManager->>Gateway: Provision TLS Secret
    Gateway-->>Admin: HTTPS Listener Ready
```

---

## 11. Validate Certificate Issuance

```bash
oc get certificate,certificaterequest,order,challenge \
  -n openbank-gateway
```

Observed certificate:

```text
NAME                 READY   SECRET
openbank-tls-https   True    api-openbank-tls-tls
```

Observed ACME Order:

```text
STATE
valid
```

Certificate issuance was observed as completed when the Certificate resource was 81 seconds old.

### Validate TLS Secret

```bash
oc get secret "$TLS_SECRET" \
  -n openbank-gateway
```

Observed:

```text
NAME                   TYPE                DATA
api-openbank-tls-tls   kubernetes.io/tls   2
```

### Inspect Public Certificate

```bash
oc get secret "$TLS_SECRET" \
  -n openbank-gateway \
  -o jsonpath='{.data.tls\.crt}' \
  | base64 -d \
  | openssl x509 -noout \
      -subject \
      -issuer \
      -dates \
      -ext subjectAltName
```

### Certificate Results

| Attribute | Observed Value |
|---|---|
| Subject | api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io |
| Issuer | Google Trust Services — WR1 |
| Valid From | 2026-12-03 19:10:43 UTC |
| Valid Until | 2027-03-03 19:10:42 UTC |
| Scheduled Renewal | 2027-02-01 19:10:42 UTC |
| Validity | Approximately 90 days |
| Certificate Ready | True |

---

## 12. Validate TLSPolicy

```bash
oc get tlspolicy openbank-tls-policy \
  -n openbank-gateway -o json | jq '.status'
```

Observed:

```text
Accepted=True
Enforced=True
```

Validate Gateway:

```bash
oc get gateway openbank-tls \
  -n openbank-gateway -o json | jq '{
    addresses: .status.addresses,
    conditions: .status.conditions,
    listeners: .status.listeners
  }'
```

The HTTPS listener transitioned to:

```text
Accepted=True
Programmed=True
ResolvedRefs=True
```

---

## 13. Troubleshooting — Gateway AddressNotAssigned

### Symptom

Although certificate issuance succeeded, the Gateway initially reported:

```text
Programmed=False
Reason=AddressNotAssigned
```

### Root Cause

The Gateway Controller provisioned a Service of type LoadBalancer.

The RHDP environment had no functioning LoadBalancer provisioning mechanism demonstrated for this Service.

### Investigation

Compare the working Gateway and the new TLS Gateway:

```bash
for GW in openbank-gateway openbank-tls
do
  echo "=== $GW ==="

  oc get gateway "$GW" \
    -n openbank-gateway -o json | jq '{
      annotations: .metadata.annotations,
      addresses: .spec.addresses,
      statusAddresses: .status.addresses
    }'

  oc get svc "${GW}-openshift-default" \
    -n openbank-gateway -o json | jq '{
      type: .spec.type
    }'
done
```

### Resolution

```bash
oc annotate gateway openbank-tls \
  -n openbank-gateway \
  networking.istio.io/service-type=ClusterIP \
  --overwrite
```

The annotation instructs this Gateway Controller implementation to use a ClusterIP Service.

### Validation

```bash
oc wait gateway/openbank-tls \
  -n openbank-gateway \
  --for=condition=Programmed \
  --timeout=120s
```

Final observed status:

```text
Accepted=True
Programmed=True
```

Gateway address:

```text
openbank-tls-openshift-default.openbank-gateway.svc.cluster.local
```

No certificate reissuance was required.

---

## 14. Expose Gateway Using TLS Passthrough

File: `manifests/tls/openshift-route.yaml`

```yaml
apiVersion: route.openshift.io/v1
kind: Route
metadata:
  name: openbank-tls-public
  namespace: openbank-gateway
spec:
  host: api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io
  to:
    kind: Service
    name: openbank-tls-openshift-default
    weight: 100
  port:
    targetPort: https
  tls:
    termination: passthrough
    insecureEdgeTerminationPolicy: Redirect
```

```bash
oc apply -f manifests/tls/openshift-route.yaml
```

Validate:

```bash
oc get route openbank-tls-public \
  -n openbank-gateway -o json | jq '.status.ingress'
```

Observed:

```text
Admitted=True
```

### Edge vs Passthrough

| Attribute | Edge | Passthrough |
|---|---|---|
| TLS Termination | OpenShift Router | RHCL Gateway |
| Router to Gateway | HTTP | TLS |
| Certificate Presented | Ingress certificate | Gateway certificate |
| TLS Policy Management | Ingress configuration | RHCL TLSPolicy |

---

## 15. External HTTPS Validation

The normal DNS lookup failed after certificate issuance.

To isolate the DNS problem, the following diagnostic command was executed from the Mac:

```bash
curl -v \
  --resolve "${TLS_HOST}:443:148.62.104.11" \
  "https://${TLS_HOST}/legacy"
```

Observed results:

```text
SSL connection using TLSv1.3
TLS_AES_256_GCM_SHA384
x25519
SSL certificate verify ok.
ALPN: server accepted h2
HTTP/2 200
```

Application response:

```json
{
  "system": "OpenBank Mainframe Simulator",
  "protocol": "HTTP",
  "version": "1.0.0",
  "request_path": "/legacy",
  "channel": "unknown"
}
```

The test successfully validated:

- External network connectivity.
- TLS Passthrough.
- TLS termination at the RHCL Gateway.
- TLS 1.3 negotiation.
- Public certificate trust.
- Hostname validation.
- HTTPRoute forwarding.
- Backend response.

The `--resolve` parameter bypasses DNS lookup without disabling TLS certificate verification.

---

## 16. Troubleshooting — Wildcard DNS and Empty Non-Terminal

### Symptom

Before certificate issuance:

```text
api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io
A 148.62.104.11
```

After certificate issuance:

```text
curl: (6) Could not resolve host
```

### Authoritative DNS Investigation

```bash
for NS in ddns01.infra.demo.redhat.com \
          ddns02.infra.demo.redhat.com
do
  echo "=== $NS ==="

  dig @"$NS" "$TLS_HOST" A \
    +norecurse +noall +comments +answer +authority

  dig @"$NS" "_acme-challenge.${TLS_HOST}" TXT \
    +norecurse +noall +comments +answer +authority

  dig @"$NS" "teste-inexistente.apps.${RHDP_DOMAIN}" A \
    +norecurse +noall +comments +answer +authority
done
```

### Observed Results

| Test | ddns01 | ddns02 |
|---|---|---|
| API A Record | Absent | Absent |
| DNS Status | NOERROR | NOERROR |
| ACME Challenge TXT | Present | Present |
| Wildcard Control | Working | Working |
| SOA Serial | 2025627926 | 2025627926 |

### Diagnosis

The observed behavior is consistent with an Empty Non-Terminal (ENT), as described by RFC 4592.

The ACME DNS-01 Challenge created a descendant of the API hostname:

```text
_acme-challenge.api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io
```

The presence of this descendant makes the API hostname implicitly exist in the DNS tree. Without an explicit A or CNAME record, wildcard synthesis is suppressed for that hostname.

The authoritative DNS servers consequently return:

```text
NOERROR
ANSWER: 0
```

This response is known as NODATA.

### Recommended Resolution

Request an explicit DNS record from the RHDP infrastructure administrators:

```dns
api-openbank-tls.apps.cluster-mbh58.dyn.redhatworkshops.io. 30 IN A 148.62.104.11
```

Alternatively, investigate cleanup of the residual ACME Challenge TXT record through the authorized infrastructure management process.

### Status

- TLSPolicy functionality: validated.
- HTTPS connectivity: validated using `--resolve`.
- Conventional public DNS resolution: blocked.
- Reason for persistence of the ACME TXT record: not established.

No RHDP DNS credentials or TSIG keys were reused or modified.

---

# LAB 07.02 — DNS Automation

## 17. DNSPolicy Fundamentals

DNSPolicy automates the publication of DNS records associated with Gateway listeners.

Its main responsibilities include:

- DNS record creation.
- Continuous reconciliation.
- DNS provider integration.
- Automatic record cleanup.
- Support for DNS-based traffic management.

### CoreDNS Integration

The RHCL distribution includes CoreDNS with a Kuadrant plugin capable of watching authoritative DNSRecord resources and serving DNS responses.

This architecture enables organizations to integrate Kubernetes-managed DNS zones with existing corporate DNS infrastructure.

---

## 18. Extract Official CoreDNS Manifest

```bash
mkdir -p manifests/dns

podman create \
  --name rhcl-bundle-150 \
  registry.redhat.io/rhcl-1/rhcl-operator-bundle:rhcl-1.5.0

podman cp \
  rhcl-bundle-150:/coredns/manifests.yaml \
  manifests/dns/coredns-manifests.yaml

podman rm rhcl-bundle-150
```

The bundle image was extracted using an ARM64 Mac. The architecture warning did not prevent file extraction.

### Official Manifest Resources

| Resource | Name |
|---|---|
| Namespace | kuadrant-coredns |
| ClusterRole | kuadrant-coredns |
| ClusterRoleBinding | kuadrant-coredns |
| ConfigMap | kuadrant-coredns |
| Service | kuadrant-coredns |
| Metrics Service | kuadrant-coredns-metrics |
| Deployment | kuadrant-coredns |

The original image digest, RBAC configuration and resource labels were preserved.

---

## 19. Adapt CoreDNS for RHDP

Since public LoadBalancer provisioning was not available, the CoreDNS Service was adapted to ClusterIP.

```bash
sed 's/type: LoadBalancer/type: ClusterIP/' \
  manifests/dns/coredns-manifests.yaml \
  > manifests/dns/coredns-lab.yaml
```

```bash
oc apply -f manifests/dns/coredns-lab.yaml
```

This adaptation enables internal DNS service operation and TCP queries through port-forward.

It does not implement public DNS delegation.

---

## 20. Configure CoreDNS Zone

File: `manifests/dns/coredns-config.yaml`

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: kuadrant-coredns
  namespace: kuadrant-coredns
data:
  Corefile: |
    openbank.test:53 {
        errors
        health
        ready
        log
        metadata
        kuadrant
    }
```

Apply:

```bash
oc apply -f manifests/dns/coredns-config.yaml

oc rollout restart deployment/kuadrant-coredns \
  -n kuadrant-coredns

oc rollout status deployment/kuadrant-coredns \
  -n kuadrant-coredns \
  --timeout=180s
```

### Corefile Directives

| Directive | Purpose |
|---|---|
| openbank.test:53 | Authoritative DNS zone |
| errors | Error logging |
| health | Health endpoint |
| ready | Readiness endpoint |
| log | DNS query logging |
| metadata | Plugin metadata |
| kuadrant | DNSRecord integration |

GeoIP configuration was intentionally omitted because geographic routing was outside the scope of this exercise.

---

## 21. Validate CoreDNS Deployment

```bash
oc get pods,svc -n kuadrant-coredns -o wide

oc logs deployment/kuadrant-coredns \
  -n kuadrant-coredns --tail=50
```

Observed:

```text
CoreDNS-1.14.7+kuadrant-0.18.0
```

Relevant log messages:

```text
creating zone informer for openbank.test.
kuadrant.io/coredns-zone-name=openbank.test
Successfully synced all required resources
```

### Service Information

| Attribute | Value |
|---|---|
| Type | ClusterIP |
| IP | 172.31.129.11 |
| DNS Ports | 53/UDP, 53/TCP |
| Metrics Service IP | 172.31.170.146 |
| Metrics Port | 9153/TCP |
| Pod Status | Running |
| Ready | 1/1 |

The existence of a metrics Service was observed; metrics collection itself was not validated.

---

## 22. Query CoreDNS from Mac

Terminal 1:

```bash
oc port-forward -n kuadrant-coredns \
  svc/kuadrant-coredns 1053:53
```

Terminal 2:

```bash
dig @127.0.0.1 -p 1053 \
  api.openbank.test A +tcp +norecurse
```

Initial result:

```text
status: NXDOMAIN
ANSWER: 0
```

TCP is required because Kubernetes port-forward does not forward UDP traffic.

---

## 23. Create CoreDNS Provider

```bash
oc create secret generic openbank-coredns-provider \
  -n openbank-gateway \
  --type=kuadrant.io/coredns \
  --from-literal=ZONES="openbank.test" \
  --dry-run=client -o yaml \
  > manifests/dns/provider.yaml
```

```bash
oc apply -f manifests/dns/provider.yaml
```

The Secret declares the DNS provider type and managed zone.

No cloud provider credentials are required for this CoreDNS configuration.

---

## 24. Create DNS Gateway

File: `manifests/dns/gateway.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: openbank-dns
  namespace: openbank-gateway
  annotations:
    networking.istio.io/service-type: ClusterIP
  labels:
    kuadrant.io/gateway: "true"
spec:
  gatewayClassName: openshift-default
  listeners:
    - name: http
      hostname: api.openbank.test
      port: 80
      protocol: HTTP
      allowedRoutes:
        namespaces:
          from: Selector
          selector:
            matchLabels:
              openbank.io/gateway-access: enabled
```

```bash
oc apply -f manifests/dns/gateway.yaml

oc wait gateway/openbank-dns \
  -n openbank-gateway \
  --for=condition=Programmed \
  --timeout=120s
```

---

## 25. Create HTTPRoute

File: `manifests/dns/route.yaml`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: legacy-dns
  namespace: openbank-core
spec:
  parentRefs:
    - name: openbank-dns
      namespace: openbank-gateway
      sectionName: http
  hostnames:
    - api.openbank.test
  rules:
    - matches:
        - path:
            type: Exact
            value: /legacy
      backendRefs:
        - name: legacy-api
          port: 8080
```

```bash
oc apply --validate=strict \
  -f manifests/dns/route.yaml
```

---

## 26. Create DNSPolicy

File: `manifests/dns/dns-policy.yaml`

```yaml
apiVersion: kuadrant.io/v1
kind: DNSPolicy
metadata:
  name: openbank-dns-policy
  namespace: openbank-gateway
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: openbank-dns
  providerRefs:
    - name: openbank-coredns-provider
```

```bash
oc apply -f manifests/dns/dns-policy.yaml
```

Validate:

```bash
oc get dnspolicy openbank-dns-policy \
  -n openbank-gateway -o json | jq '.status'
```

Observed:

```text
Accepted=True
Enforced=True
totalRecords=1
```

The interval between Accepted and Enforced was five seconds.

---

## 27. Inspect Generated DNSRecords

```bash
oc get dnsrecords.kuadrant.io \
  -n openbank-gateway
```

Observed resources:

```text
NAME                            READY
authoritative-record-18wwq3v0   True
openbank-dns-http               True
```

Inspect details:

```bash
oc get dnsrecords.kuadrant.io \
  -n openbank-gateway -o json | jq '
  .items[] | {
    name: .metadata.name,
    labels: .metadata.labels,
    spec: .spec,
    status: .status
  }'
```

### Endpoint Record

```text
openbank-dns-http
```

Represents the DNS endpoint associated with the Gateway listener.

### Authoritative Record

```text
authoritative-record-18wwq3v0
```

Represents the authoritative record reconciled by the DNS Operator.

Relevant labels:

```yaml
kuadrant.io/authoritative-record: "true"
kuadrant.io/coredns-zone-name: openbank.test
kuadrant.io/dns-provider-name: coredns
```

These labels associate the authoritative record with the zone watched by the Kuadrant CoreDNS plugin.

### Generated CNAME

```dns
api.openbank.test. 60 IN CNAME openbank-dns-openshift-default.openbank-gateway.svc.cluster.local.
```

### Generated TXT

An additional TXT record was generated for ownership tracking.

```text
kuadrant-2c3e4919-cname-api.openbank.test
```

This record contains metadata used to identify ownership of the managed DNS endpoint.

It is unrelated to ACME certificate validation.

---

## 28. Validate Authoritative DNS Resolution

```bash
dig @127.0.0.1 -p 1053 \
  api.openbank.test CNAME +tcp +norecurse
```

Observed result:

```text
status: NOERROR
flags: qr aa
ANSWER: 1

api.openbank.test. 60 IN CNAME openbank-dns-openshift-default.openbank-gateway.svc.cluster.local.
```

### DNS Response Interpretation

| Attribute | Meaning |
|---|---|
| NOERROR | Successful DNS response |
| aa | Authoritative Answer |
| CNAME | Alias to Gateway Service hostname |
| TTL 60 | Cache lifetime in seconds |

A query for type A also returned the CNAME.

The dedicated CoreDNS is authoritative for `openbank.test`, but does not recursively resolve the destination Service hostname.

---

## 29. DNS Lifecycle Management

### 29.1 Delete DNSPolicy

```bash
oc delete dnspolicy openbank-dns-policy \
  -n openbank-gateway
```

Observe cleanup:

```bash
oc get dnsrecords.kuadrant.io \
  -n openbank-gateway -w
```

Final result:

```text
No resources found in openbank-gateway namespace.
```

Query DNS:

```bash
dig @127.0.0.1 -p 1053 \
  api.openbank.test A +tcp +norecurse
```

Observed:

```text
status: NXDOMAIN
ANSWER: 0
```

### 29.2 Recreate DNSPolicy

```bash
oc apply -f manifests/dns/dns-policy.yaml

oc wait dnspolicy/openbank-dns-policy \
  -n openbank-gateway \
  --for=condition=Enforced \
  --timeout=120s
```

```bash
oc get dnsrecords.kuadrant.io \
  -n openbank-gateway
```

Observed:

```text
NAME                            READY
authoritative-record-18wwq3v0   True
openbank-dns-http               True
```

Query again:

```bash
dig @127.0.0.1 -p 1053 \
  api.openbank.test CNAME +tcp +norecurse
```

Observed:

```text
status: NOERROR
ANSWER: 1
```

### Lifecycle Summary

```mermaid
stateDiagram-v2
    [*] --> NXDOMAIN
    NXDOMAIN --> Published: Create DNSPolicy
    Published --> NXDOMAIN: Delete DNSPolicy
    NXDOMAIN --> Restored: Recreate DNSPolicy
    Restored --> Published
```

The DNS Operator automatically removed and recreated the managed records.

No manual DNS record changes or CoreDNS restarts were required during the lifecycle experiment.

---

## 30. Consume API from Mac

Keep the CoreDNS port-forward running.

Open another terminal:

```bash
oc port-forward -n openbank-gateway \
  svc/openbank-dns-openshift-default 8080:80
```

Query the generated DNS record:

```bash
dig @127.0.0.1 -p 1053 \
  api.openbank.test CNAME +tcp +short
```

Access the API:

```bash
curl -v \
  --connect-to api.openbank.test:80:127.0.0.1:8080 \
  http://api.openbank.test/legacy
```

Observed:

```text
GET /legacy HTTP/1.1
Host: api.openbank.test

HTTP/1.1 200 OK
```

Application response:

```json
{
  "system": "OpenBank Mainframe Simulator",
  "protocol": "HTTP",
  "version": "1.0.0",
  "request_path": "/legacy",
  "channel": "unknown"
}
```

### Important Limitation

The `--connect-to` parameter preserves the original HTTP hostname while redirecting the TCP connection to the local port-forward.

This validates Gateway routing but does not use the CNAME response to establish the connection.

DNS publication and HTTP connectivity were therefore validated independently.

---

## 31. Acceptance Criteria

### LAB 07.01 — TLS Automation

| ID | Test | Result |
|---|---|---|
| TLS-01 | HTTPS Gateway creation | PASS |
| TLS-02 | TLSPolicy Accepted | PASS |
| TLS-03 | TLSPolicy Enforced | PASS |
| TLS-04 | Automated Certificate creation | PASS |
| TLS-05 | ACME DNS-01 integration | PASS |
| TLS-06 | Automated TLS Secret creation | PASS |
| TLS-07 | OpenShift Route Passthrough | PASS |
| TLS-08 | TLS 1.3 and certificate verification | PASS |
| TLS-09 | External HTTPS with --resolve | PASS |
| TLS-10 | Conventional public DNS resolution | BLOCKED |

### LAB 07.02 — DNS Automation

| ID | Test | Result |
|---|---|---|
| DNS-01 | Dedicated CoreDNS deployment | PASS |
| DNS-02 | Kuadrant plugin synchronization | PASS |
| DNS-03 | DNSPolicy Accepted and Enforced | PASS |
| DNS-04 | Automated DNSRecord creation | PASS |
| DNS-05 | Authoritative DNS response | PASS |
| DNS-06 | Automated CNAME publication | PASS |
| DNS-07 | Automatic DNSRecord cleanup | PASS |
| DNS-08 | Automatic DNSRecord recreation | PASS |
| DNS-09 | API consumption through port-forward | PASS |
| DNS-10 | Public DNS delegation | BLOCKED |

### Consolidated Results

| Metric | Value |
|---|---|
| Total Acceptance Criteria | 20 |
| Passed | 18 |
| Blocked | 2 |
| Failed Product Functionality | None observed |
| Validated Criteria | 90% |

The two blocked criteria relate to public DNS infrastructure and were not considered product functionality failures.

---

## 32. Infrastructure Limitations

### Public DNS Delegation

The RHDP environment uses the authoritative zone:

```text
dyn.redhatworkshops.io
```

Authoritative servers:

```text
ddns01.infra.demo.redhat.com
ddns02.infra.demo.redhat.com
```

The desired public OpenBank subzone was not delegated:

```text
openbank.cluster-mbh58.dyn.redhatworkshops.io
```

A production-like public CoreDNS deployment would require:

- Authorized DNS subzone delegation.
- Reachable authoritative DNS endpoints.
- UDP and TCP connectivity on port 53.
- Externally reachable Gateway addresses.
- Appropriate DNS and network security controls.

### Additional Limitations

- Public DNS resolution for the dedicated TLS hostname remains blocked by behavior consistent with Empty Non-Terminal.
- Certificate renewal was scheduled but not experimentally validated.
- DNS health checks were not validated.
- Weighted and geographic routing were not validated.
- Multicluster DNS coordination was not validated.
- DNS-based failover was not validated.
- Regression testing of the previous modules was not recorded at module closure.

These capabilities remain candidates for subsequent modules.

---

## 33. Key Learnings

### TLS Management

TLSPolicy provides declarative automation of certificate provisioning through cert-manager.

Certificate management is independent of DNS address management.

### DNS Management

DNSPolicy automates the lifecycle of DNS records associated with Gateway listeners.

DNSRecord resources separate endpoint intent from authoritative DNS reconciliation.

### DNS and Network Connectivity

A valid DNS response does not guarantee network reachability.

The published CNAME in this laboratory points to an internal Kubernetes Service hostname.

### Infrastructure Integration

TLS Passthrough allows the existing OpenShift Ingress Router to provide external connectivity while preserving TLS termination at the RHCL Gateway.

### Operational Troubleshooting

Gateway conditions must be inspected independently from listener conditions.

A valid certificate does not guarantee that the Gateway has an available network address.

Wildcard DNS and ACME DNS-01 interactions must be considered when designing certificate automation.

---

## 34. Business Value

| Capability | Business Value |
|---|---|
| TLSPolicy | Reduces manual certificate provisioning |
| cert-manager Integration | Supports automated certificate lifecycle management |
| DNSPolicy | Reduces manual DNS administration |
| DNS as Code | Enables declarative configuration and GitOps workflows |
| CoreDNS Integration | Enables integration with existing DNS infrastructure |
| Automated Record Cleanup | Reduces orphaned DNS entries |
| TLS Passthrough | Enables Gateway-level TLS termination |
| Public Certificate Integration | Supports trusted external API connectivity |
| Centralized Policy Management | Improves platform governance and standardization |

---

## 35. Resources Preserved for Subsequent Modules

| Resource | Namespace |
|---|---|
| Gateway/openbank-tls | openbank-gateway |
| TLSPolicy/openbank-tls-policy | openbank-gateway |
| Route/openbank-tls-public | openbank-gateway |
| Certificate/openbank-tls-https | openbank-gateway |
| Secret/api-openbank-tls-tls | openbank-gateway |
| HTTPRoute/legacy-tls | openbank-core |
| Gateway/openbank-dns | openbank-gateway |
| DNSPolicy/openbank-dns-policy | openbank-gateway |
| Secret/openbank-coredns-provider | openbank-gateway |
| HTTPRoute/legacy-dns | openbank-core |
| Deployment/kuadrant-coredns | kuadrant-coredns |
| Service/kuadrant-coredns | kuadrant-coredns |

These resources were intentionally preserved for future security, observability and disaster recovery experiments.

---

## 36. References

- Red Hat Connectivity Link 1.5 — Configure
  - Section 1.1.3: Create your Gateway object.
  - Section 1.2: Add a TLS certificate issuer.
  - Section 1.2.1: Set a TLS policy.
  - Section 1.3: Set the DNS policy.
  - Chapter 2: Use on-premise DNS with CoreDNS.
  - Section 2.4: Use CoreDNS with a single cluster.
- Kubernetes Gateway API.
- cert-manager Certificate and ACME documentation.
- RFC 4592 — The Role of Wildcards in the Domain Name System.
- OpenShift Route TLS termination concepts.

---

## 37. Module Completion

**Status: COMPLETED WITH INFRASTRUCTURE LIMITATIONS**

Completion date: December 4, 2026.

Functional validation of TLSPolicy and DNSPolicy was completed successfully.

**Acceptance criteria: 18/20 PASS.**

Public DNS delegation and unrestricted public hostname resolution remain outside the validated scope.

---

## 38. Next Module

# Module 08 — Service Mesh, Remote APIs and Egress Gateway

The next module will introduce the second OpenShift cluster and explore the ability of Red Hat Connectivity Link to manage APIs hosted outside its local cluster.

Planned topics:

- Cross-cluster API connectivity.
- External API management.
- Red Hat OpenShift Service Mesh.
- ServiceEntry.
- DestinationRule.
- TLS Origination.
- Centralized authentication for remote APIs.
- Rate limiting for remote APIs.
- Egress Gateway.
- Credential injection.
- TokenRateLimitPolicy.
- Integration with external AI model endpoints.

The objective is to demonstrate that API governance can be centralized even when backend applications are distributed across different infrastructure environments.