raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/policies/accounts-auth.yaml
apiVersion: kuadrant.io/v1
kind: AuthPolicy
metadata:
  name: accounts-auth
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: accounts
  rules:
    authentication:
      api-key:
        apiKey:
          allNamespaces: false
          selector:
            matchLabels:
              kuadrant.io/apikey: "true"
              devportal.kuadrant.io/enforcement: "true"
              devportal.kuadrant.io/apiproduct-namespace: openbank-core
              devportal.kuadrant.io/apiproduct: openbank-accounts
        credentials:
          authorizationHeader:
            prefix: Bearer
EOF

oc apply --dry-run=server \
  -f manifests/policies/accounts-auth.yaml

oc apply -f manifests/policies/accounts-auth.yaml
authpolicy.kuadrant.io/accounts-auth created (server dry run)
authpolicy.kuadrant.io/accounts-auth created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc wait authpolicy/accounts-auth \
  -n openbank-core \
  --for=condition=Enforced \
  --timeout=120s
authpolicy.kuadrant.io/accounts-auth condition met
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/policies/accounts-plans.yaml
apiVersion: extensions.kuadrant.io/v1alpha1
kind: PlanPolicy
metadata:
  name: accounts-plans
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: accounts
  plans:
    - tier: standard
      predicate: |
        has(auth.identity) &&
        auth.identity.metadata.annotations["secret.kuadrant.io/plan-id"] == "standard"
      limits:
        custom:
          - limit: 30
            window: 1m
EOF

oc apply -f manifests/policies/accounts-plans.yaml
planpolicy.extensions.kuadrant.io/accounts-plans created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc wait planpolicy/accounts-plans \
  -n openbank-core \
  --for=condition=Enforced \
  --timeout=120s
planpolicy.extensions.kuadrant.io/accounts-plans condition met
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % cat <<EOF > manifests/api-management/accounts-product.yaml
apiVersion: devportal.kuadrant.io/v1alpha1
kind: APIProduct
metadata:
  name: openbank-accounts
  namespace: openbank-core
spec:
  displayName: OpenBank Accounts API
  version: "1.0.0"

  description: >
    Provides access to fictional bank account
    information for authorized internal applications.

  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: accounts

  publishStatus: Published
  approvalMode: automatic

  documentation:
    openAPISpecURL: ${BASE_URL}/documentation/accounts/openapi.json

  contact:
    team: Core Banking Team

  tags:
    - banking
    - accounts
    - openbank
    - rest
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply --dry-run=server \
  -f manifests/api-management/accounts-product.yaml

oc apply \
  -f manifests/api-management/accounts-product.yaml
apiproduct.devportal.kuadrant.io/openbank-accounts created (server dry run)

apiproduct.devportal.kuadrant.io/openbank-accounts created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproducts -n openbank-core
NAME                          AGE
openbank-accounts             6s
openbank-customers-api-9175   4d15h
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproduct openbank-accounts \
  -n openbank-core -o json | jq '{
    approvalMode: .spec.approvalMode,
    publishStatus: .spec.publishStatus,
    conditions: .status.conditions,
    plans: .status.discoveredPlans
  }'
{
  "approvalMode": "automatic",
  "publishStatus": "Published",
  "conditions": [
    {
      "lastTransitionTime": "2026-12-01T12:53:12Z",
      "message": "Discovered PlanPolicy accounts-plans targeting HTTPRoute accounts",
      "reason": "Found",
      "status": "True",
      "type": "PlanPolicyDiscovered"
    },
    {
      "lastTransitionTime": "2026-12-01T12:53:12Z",
      "message": "Discovered AuthPolicy accounts-auth targeting HTTPRoute accounts",
      "reason": "Found",
      "status": "True",
      "type": "AuthPolicyDiscovered"
    },
    {
      "lastTransitionTime": "2026-12-01T12:53:12Z",
      "message": "No JWT/OIDC authentication configured in AuthPolicy",
      "reason": "NoOIDCAuth",
      "status": "False",
      "type": "OIDCDiscovered"
    },
    {
      "lastTransitionTime": "2026-12-01T12:53:12Z",
      "message": "HTTPRoute openbank-core/accounts accepted",
      "reason": "HTTPRouteAccepted",
      "status": "True",
      "type": "Ready"
    },
    {
      "lastTransitionTime": "2026-12-01T12:53:12Z",
      "message": "failed to fetch OpenAPI spec from https://api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io/documentation/accounts/openapi.json: unexpected status code 404. Controller will not retry; the spec needs to change",
      "reason": "FetchFailed",
      "status": "False",
      "type": "OpenAPISpecReady"
    }
  ],
  "plans": [
    {
      "limits": {
        "custom": [
          {
            "limit": 30,
            "window": "1m"
          }
        ]
      },
      "tier": "standard"
    }
  ]
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 