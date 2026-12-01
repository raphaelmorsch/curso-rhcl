raphaelmorsch@ramoreir-mac openbank-lab % clear

raphaelmorsch@ramoreir-mac openbank-lab % read -s "API_KEY?Silver API Key 01: "
echo

read -s "API_KEY_2?Silver API Key 03: "
echo

read -s "API_KEY_BRONZE?Bronze API Key: "
echo
Silver API Key 01: 
Silver API Key 03: 
Bronze API Key: 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % export BASE_URL=https://api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io

test_api() {
  local KEY="$1"
  local REQUESTS="$2"

  for i in $(seq 1 "$REQUESTS")
  do
    curl -sS \
      --max-time 5 \
      -o /dev/null \
      -w '%{http_code}\n' \
      "${BASE_URL}/customers" \
      -H "Authorization: Bearer ${KEY}"
  done | sort | uniq -c
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65

date

echo "=== SILVER 01 ==="
test_api "$API_KEY" 15

echo "=== SILVER 03 ==="
test_api "$API_KEY_2" 15

echo "=== BRONZE ==="
test_api "$API_KEY_BRONZE" 10

date
seg 30 nov 2026 16:22:50 -03
=== SILVER 01 ===
  15 200
=== SILVER 03 ===
   5 200
  10 429
=== BRONZE ===
   5 200
   5 429
seg 30 nov 2026 16:23:11 -03
raphaelmorsch@ramoreir-mac openbank-lab % oc get authconfigs.authorino.kuadrant.io -A
NAMESPACE         NAME                                                               READY   HOSTS
kuadrant-system   bb68efe11202b994522ba6932d18df9f37bd609de8ec0ae9a210f527e7e8814c   true    1/1
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authpolicy customers-auth \
  -n openbank-core -o json | jq '.spec'
{
  "rules": {
    "authentication": {
      "api-key": {
        "apiKey": {
          "allNamespaces": false,
          "selector": {
            "matchLabels": {
              "devportal.kuadrant.io/apiproduct": "openbank-customers-api-9175",
              "devportal.kuadrant.io/apiproduct-namespace": "openbank-core",
              "devportal.kuadrant.io/enforcement": "true",
              "kuadrant.io/apikey": "true"
            }
          }
        },
        "credentials": {
          "authorizationHeader": {
            "prefix": "Bearer"
          }
        },
        "metrics": false,
        "priority": 0
      }
    }
  },
  "targetRef": {
    "group": "gateway.networking.k8s.io",
    "kind": "HTTPRoute",
    "name": "customers"
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authconfigs.authorino.kuadrant.io -A \
  -o json | jq '
  .items[] |
  select(
    (.metadata.name | contains("openbank")) or
    (.spec | tostring | contains("customers"))
  ) |
  {
    name: .metadata.name,
    namespace: .metadata.namespace,
    authentication: .spec.authentication,
    metadata: .spec.metadata,
    authorization: .spec.authorization,
    response: .spec.response
  }'
{
  "name": "bb68efe11202b994522ba6932d18df9f37bd609de8ec0ae9a210f527e7e8814c",
  "namespace": "kuadrant-system",
  "authentication": {
    "api-key": {
      "apiKey": {
        "allNamespaces": false,
        "selector": {
          "matchLabels": {
            "devportal.kuadrant.io/apiproduct": "openbank-customers-api-9175",
            "devportal.kuadrant.io/apiproduct-namespace": "openbank-core",
            "devportal.kuadrant.io/enforcement": "true",
            "kuadrant.io/apikey": "true"
          }
        }
      },
      "credentials": {
        "authorizationHeader": {
          "prefix": "Bearer"
        }
      },
      "metrics": false,
      "priority": 0
    }
  },
  "metadata": null,
  "authorization": null,
  "response": {
    "success": {
      "dynamicMetadata": {
        "kuadrant": {
          "json": {
            "properties": {
              "plan": {
                "expression": "[\"bronze\", \"silver\", \"gold\"]\n  .filter(i, i in\n    [{\n    \"bronze\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"bronze\",\n    \"silver\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"silver\",\n    \"gold\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"gold\",\n    }].map(m, m.filter(key, m[key]))[0])[0]"
              }
            }
          },
          "metrics": false,
          "priority": 0
        }
      }
    }
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % mkdir -p manifests/backup
raphaelmorsch@ramoreir-mac openbank-lab % mkdir -p manifests/policies
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % for RESOURCE in authpolicy planpolicy ratelimitpolicy
do
  NAME=customers-plans

  if [ "$RESOURCE" = "authpolicy" ]; then
    NAME=customers-auth
  fi

  oc get "$RESOURCE" "$NAME" \
    -n openbank-core -o json \
    | jq '{
        apiVersion,
        kind,
        metadata: {
          name: .metadata.name,
          namespace: .metadata.namespace
        },
        spec
      }' > "manifests/backup/${RESOURCE}-${NAME}.json"
done
raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/policies/customers-identity-patch.yaml
spec:
  rules:
    response:
      success:
        filters:
          identity:
            json:
              properties:
                subscription_id:
                  expression: |
                    auth.identity.metadata.labels["devportal.kuadrant.io/apikey-namespace"]
                    + "/" +
                    auth.identity.metadata.labels["devportal.kuadrant.io/apikey"]
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc patch authpolicy customers-auth \
  -n openbank-core \
  --type=merge \
  --patch-file manifests/policies/customers-identity-patch.yaml \
  --dry-run=server -o yaml
apiVersion: kuadrant.io/v1
kind: AuthPolicy
metadata:
  annotations:
    kubectl.kubernetes.io/last-applied-configuration: |
      {"apiVersion":"kuadrant.io/v1","kind":"AuthPolicy","metadata":{"annotations":{},"name":"customers-auth","namespace":"openbank-core"},"spec":{"rules":{"authentication":{"api-key":{"apiKey":{"allNamespaces":false,"selector":{"matchLabels":{"devportal.kuadrant.io/apiproduct":"openbank-customers","devportal.kuadrant.io/apiproduct-namespace":"openbank-core","devportal.kuadrant.io/enforcement":"true","kuadrant.io/apikey":"true"}}},"credentials":{"authorizationHeader":{"prefix":"Bearer"}}}}},"targetRef":{"group":"gateway.networking.k8s.io","kind":"HTTPRoute","name":"customers"}}}
  creationTimestamp: "2026-11-27T12:20:40Z"
  generation: 6
  name: customers-auth
  namespace: openbank-core
  resourceVersion: "2850565"
  uid: 261fba2e-bbd7-454d-af98-740245d8251f
spec:
  rules:
    authentication:
      api-key:
        apiKey:
          allNamespaces: false
          selector:
            matchLabels:
              devportal.kuadrant.io/apiproduct: openbank-customers-api-9175
              devportal.kuadrant.io/apiproduct-namespace: openbank-core
              devportal.kuadrant.io/enforcement: "true"
              kuadrant.io/apikey: "true"
        credentials:
          authorizationHeader:
            prefix: Bearer
        metrics: false
        priority: 0
    response:
      success:
        filters:
          identity:
            json:
              properties:
                subscription_id:
                  expression: |
                    auth.identity.metadata.labels["devportal.kuadrant.io/apikey-namespace"]
                    + "/" +
                    auth.identity.metadata.labels["devportal.kuadrant.io/apikey"]
            metrics: false
            priority: 0
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: customers
status:
  conditions:
  - lastTransitionTime: "2026-11-27T12:20:40Z"
    message: AuthPolicy has been accepted
    reason: Accepted
    status: "True"
    type: Accepted
  - lastTransitionTime: "2026-11-27T18:44:28Z"
    message: AuthPolicy has been successfully enforced
    reason: Enforced
    status: "True"
    type: Enforced
  observedGeneration: 5
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc patch authpolicy customers-auth \
  -n openbank-core \
  --type=merge \
  --patch-file manifests/policies/customers-identity-patch.yaml
authpolicy.kuadrant.io/customers-auth patched
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authconfigs.authorino.kuadrant.io \
  -n kuadrant-system \
  -o json | jq '
  .items[] |
  select(.spec | tostring | contains("customers")) |
  {
    name: .metadata.name,
    dynamicMetadata: .spec.response.success.dynamicMetadata
  }'
{
  "name": "bb68efe11202b994522ba6932d18df9f37bd609de8ec0ae9a210f527e7e8814c",
  "dynamicMetadata": {
    "identity": {
      "json": {
        "properties": {
          "subscription_id": {
            "expression": "auth.identity.metadata.labels[\"devportal.kuadrant.io/apikey-namespace\"]\n+ \"/\" +\nauth.identity.metadata.labels[\"devportal.kuadrant.io/apikey\"]\n"
          }
        }
      },
      "metrics": false,
      "priority": 0
    },
    "kuadrant": {
      "json": {
        "properties": {
          "plan": {
            "expression": "[\"bronze\", \"silver\", \"gold\"]\n  .filter(i, i in\n    [{\n    \"bronze\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"bronze\",\n    \"silver\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"silver\",\n    \"gold\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"gold\",\n    }].map(m, m.filter(key, m[key]))[0])[0]"
          }
        }
      },
      "metrics": false,
      "priority": 0
    }
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authpolicy customers-auth \
  -n openbank-core \
  -o json | jq '{
    generation: .metadata.generation,
    status: .status
  }'
{
  "generation": 6,
  "status": {
    "conditions": [
      {
        "lastTransitionTime": "2026-11-27T12:20:40Z",
        "message": "AuthPolicy has been accepted",
        "reason": "Accepted",
        "status": "True",
        "type": "Accepted"
      },
      {
        "lastTransitionTime": "2026-11-30T19:35:12Z",
        "message": "AuthPolicy has been successfully enforced",
        "reason": "Enforced",
        "status": "True",
        "type": "Enforced"
      }
    ],
    "observedGeneration": 6
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS -o /dev/null \
  -w 'HTTP %{http_code}\n' \
  "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY}"
HTTP 401
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS -o /dev/null \
  -w 'HTTP %{http_code}\n' \
  "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY}"
HTTP 200
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % >....                                                                                                              
    name: openbank-gateway
    sectionName: http

  overrides:
    strategy: merge

    limits:
      bronze:
        rates:
          - limit: 5
            window: 1m
        when:
          - predicate: |
              auth.kuadrant.plan == "bronze"
        counters:
          - expression: auth.identity.subscription_id

      silver:
        rates:
          - limit: 20
            window: 1m
        when:
          - predicate: |
              auth.kuadrant.plan == "silver"
        counters:
          - expression: auth.identity.subscription_id

      gold:
        rates:
          - limit: 100
            window: 1m
        when:
          - predicate: |
              auth.kuadrant.plan == "gold"
        counters:
          - expression: auth.identity.subscription_id
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply --dry-run=server \
  -f manifests/policies/openbank-subscription-limits.yaml
ratelimitpolicy.kuadrant.io/openbank-subscription-limits created (server dry run)
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply \
  -f manifests/policies/openbank-subscription-limits.yaml
ratelimitpolicy.kuadrant.io/openbank-subscription-limits created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy -A
NAMESPACE          NAME                           AGE
openbank-core      customers-plans                3d7h
openbank-gateway   openbank-subscription-limits   8s
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy openbank-subscription-limits \
  -n openbank-gateway \
  -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-30T19:40:09Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-11-30T19:40:09Z",
      "message": "validation issues: [ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^ ERROR: <input>:1:1: undeclared reference to 'auth' (in container '')\n | auth.kuadrant.plan == \"bronze\"\n | ^]",
      "reason": "InvalidCelExpression",
      "status": "False",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy customers-plans \
  -n openbank-core \
  -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-27T12:25:20Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-11-30T19:40:09Z",
      "message": "RateLimitPolicy is overridden by [openbank-gateway/openbank-subscription-limits]",
      "reason": "Overridden",
      "status": "False",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get planpolicy customers-plans \
  -n openbank-core \
  -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-30T19:40:09Z",
      "message": "PlanPolicy has encountered some issues: RateLimitPolicy customers-plans is not enforced",
      "reason": "Unknown",
      "status": "False",
      "type": "Accepted"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproduct openbank-customers-api-9175 \
  -n openbank-core \
  -o json | jq '{
    conditions: .status.conditions,
    plans: .status.discoveredPlans
  }'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-27T12:25:20Z",
      "message": "Discovered PlanPolicy customers-plans targeting HTTPRoute customers",
      "reason": "Found",
      "status": "True",
      "type": "PlanPolicyDiscovered"
    },
    {
      "lastTransitionTime": "2026-11-30T19:35:12Z",
      "message": "Discovered AuthPolicy customers-auth targeting HTTPRoute customers",
      "reason": "Found",
      "status": "True",
      "type": "AuthPolicyDiscovered"
    },
    {
      "lastTransitionTime": "2026-11-26T21:33:20Z",
      "message": "No JWT/OIDC authentication configured in AuthPolicy",
      "reason": "NoOIDCAuth",
      "status": "False",
      "type": "OIDCDiscovered"
    },
    {
      "lastTransitionTime": "2026-11-26T21:33:20Z",
      "message": "HTTPRoute openbank-core/customers accepted",
      "reason": "HTTPRouteAccepted",
      "status": "True",
      "type": "Ready"
    },
    {
      "lastTransitionTime": "2026-11-26T21:33:20Z",
      "message": "OpenAPI spec was successfully fetched",
      "reason": "SpecFetched",
      "status": "True",
      "type": "OpenAPISpecReady"
    }
  ],
  "plans": [
    {
      "limits": {
        "custom": [
          {
            "limit": 5,
            "window": "1m"
          }
        ]
      },
      "tier": "bronze"
    },
    {
      "limits": {
        "custom": [
          {
            "limit": 20,
            "window": "1m"
          }
        ]
      },
      "tier": "silver"
    },
    {
      "limits": {
        "custom": [
          {
            "limit": 100,
            "window": "1m"
          }
        ]
      },
      "tier": "gold"
    }
  ]
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc delete ratelimitpolicy openbank-subscription-limits \
  -n openbank-gateway
ratelimitpolicy.kuadrant.io "openbank-subscription-limits" deleted
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc wait ratelimitpolicy/customers-plans \
  -n openbank-core \
  --for=condition=Enforced \
  --timeout=120s
ratelimitpolicy.kuadrant.io/customers-plans condition met
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc wait planpolicy/customers-plans \
  -n openbank-core \
  --for=condition=Enforced \
  --timeout=120s
planpolicy.extensions.kuadrant.io/customers-plans condition met
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get planpolicy customers-plans \
  -n openbank-core -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-30T19:42:27Z",
      "message": "PlanPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-11-30T19:42:27Z",
      "message": "PlanPolicy has been successfully enforced",
      "reason": "Enforced",
      "status": "True",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy customers-plans \
  -n openbank-core -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-11-27T12:25:20Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-11-30T19:42:27Z",
      "message": "RateLimitPolicy has been successfully enforced",
      "reason": "Enforced",
      "status": "True",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65

echo "=== SILVER 01 ==="
test_api "$API_KEY" 25
=== SILVER 01 ===
  20 200
   5 429
raphaelmorsch@ramoreir-mac openbank-lab %                          
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply --dry-run=server \
  -f manifests/experiments/customers-individual-auth.yaml 
authpolicy.kuadrant.io/customers-individual-auth created (server dry run)
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply \
  -f manifests/experiments/customers-individual-auth.yaml
authpolicy.kuadrant.io/customers-individual-auth created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % export GATEWAY_HOST=api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io

export BASE_URL=https://${GATEWAY_HOST}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml
The HTTPRoute "customers-individual" is invalid: spec.hostnames[0]: Invalid value: "${GATEWAY_HOST}": spec.hostnames[0] in body should match '^(\*\.)?[a-z0-9]([-a-z0-9]*[a-z0-9])?(\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*$'
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % cat <<EOF 
heredoc> apiVersion: gateway.networking.k8s.io/v1
heredoc> kind: HTTPRoute
heredoc> metadata:
heredoc>   name: customers-indivudual
heredoc>   namespace: openbank-core
heredoc> spec:
heredoc>   parentRefs:
heredoc>     - name: openbank-gateway
heredoc>       namespace: openbank-gateway
heredoc>       sectionName: http
heredoc>   hostnames:
heredoc>     - - "${GATEWAY_HOST}"
heredoc>   rules:
heredoc>     - matches:
heredoc>         - path:
heredoc>             type: PathPrefix
heredoc>             value: /individual/customers
heredoc>       filters:
heredoc>         - type: URLRewrite
heredoc>             urlRewrite:
heredoc>               path: /customers
heredoc>               type: ReplacePrefixMatch
heredoc>       backendRefs:
heredoc>         - name: customers-api
heredoc>           port: 8080
heredoc> EOF
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: customers-indivudual
  namespace: openbank-core
spec:
  parentRefs:
    - name: openbank-gateway
      namespace: openbank-gateway
      sectionName: http
  hostnames:
    - - "api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io"
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /individual/customers
      filters:
        - type: URLRewrite
            urlRewrite:
              path: /customers
              type: ReplacePrefixMatch
      backendRefs:
        - name: customers-api
          port: 8080
raphaelmorsch@ramoreir-mac openbank-lab % cat <<EOF > manifests/experiments/customers-individual-route.yaml 
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: customers-indivudual
  namespace: openbank-core
spec:
  parentRefs:
    - name: openbank-gateway
      namespace: openbank-gateway
      sectionName: http
  hostnames:
    - - "${GATEWAY_HOST}"
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /individual/customers
      filters:
        - type: URLRewrite
            urlRewrite:
              path: /customers
              type: ReplacePrefixMatch
      backendRefs:
        - name: customers-api
          port: 8080
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml         
error: error parsing manifests/experiments/customers-individual-route.yaml: error converting YAML to JSON: yaml: line 20: mapping values are not allowed in this context
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml
The HTTPRoute "customers-indivudual" is invalid: 
* spec.rules[0].filters[0].urlRewrite.path: Invalid value: "string": spec.rules[0].filters[0].urlRewrite.path in body must be of type object: "string"
* <nil>: Invalid value: "null": some validation rules were not checked because the object was invalid; correct the existing errors to complete validation
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml
The HTTPRoute "customers-individual" is invalid: 
* spec.rules[0].filters[0].urlRewrite.path: Invalid value: "string": spec.rules[0].filters[0].urlRewrite.path in body must be of type object: "string"
* <nil>: Invalid value: "null": some validation rules were not checked because the object was invalid; correct the existing errors to complete validation
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml
The HTTPRoute "customers-individual" is invalid: 
* spec.rules[0].filters[0].urlRewrite.path: Invalid value: "string": spec.rules[0].filters[0].urlRewrite.path in body must be of type object: "string"
* <nil>: Invalid value: "null": some validation rules were not checked because the object was invalid; correct the existing errors to complete validation
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml
The HTTPRoute "customers-individual" is invalid: 
* spec.rules[0].filters[0].urlRewrite.path: Invalid value: "string": spec.rules[0].filters[0].urlRewrite.path in body must be of type object: "string"
* <nil>: Invalid value: "null": some validation rules were not checked because the object was invalid; correct the existing errors to complete validation
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml --dry-run 
W1201 09:03:16.428663   42373 helpers.go:703] --dry-run is deprecated and can be replaced with --dry-run=client.
httproute.gateway.networking.k8s.io/customers-individual created (dry run)
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml          
The HTTPRoute "customers-individual" is invalid: 
* spec.rules[0].filters[0].urlRewrite.path: Invalid value: "string": spec.rules[0].filters[0].urlRewrite.path in body must be of type object: "string"
* <nil>: Invalid value: "null": some validation rules were not checked because the object was invalid; correct the existing errors to complete validation
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/experiments/customers-individual-route.yaml 
httproute.gateway.networking.k8s.io/customers-individual created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS -o /dev/null \
  -w 'HTTP %{http_code}\n' \
  "${BASE_URL}/individual/customers" \
  -H "Authorization: Bearer ${API_KEY}"
HTTP 200
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authconfigs.authorino.kuadrant.io \
  -n kuadrant-system \
  -o json | jq '
  .items[] |
  {
    name: .metadata.name,
    hosts: .spec.hosts,
    dynamicMetadata: .spec.response.success.dynamicMetadata
  }'
{
  "name": "1612a59d961c7770654bf9e9ba17dc101b2fe6c3723a31985a206c360d0f36c1",
  "hosts": [
    "1612a59d961c7770654bf9e9ba17dc101b2fe6c3723a31985a206c360d0f36c1"
  ],
  "dynamicMetadata": {
    "identity": {
      "json": {
        "properties": {
          "plan": {
            "expression": "auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"]\n"
          },
          "subscription_id": {
            "expression": "auth.identity.metadata.labels[\"devportal.kuadrant.io/apikey-namespace\"]\n+ \"/\" +\nauth.identity.metadata.labels[\"devportal.kuadrant.io/apikey\"]\n"
          }
        }
      },
      "metrics": false,
      "priority": 0
    }
  }
}
{
  "name": "bb68efe11202b994522ba6932d18df9f37bd609de8ec0ae9a210f527e7e8814c",
  "hosts": [
    "bb68efe11202b994522ba6932d18df9f37bd609de8ec0ae9a210f527e7e8814c"
  ],
  "dynamicMetadata": {
    "identity": {
      "json": {
        "properties": {
          "subscription_id": {
            "expression": "auth.identity.metadata.labels[\"devportal.kuadrant.io/apikey-namespace\"]\n+ \"/\" +\nauth.identity.metadata.labels[\"devportal.kuadrant.io/apikey\"]\n"
          }
        }
      },
      "metrics": false,
      "priority": 0
    },
    "kuadrant": {
      "json": {
        "properties": {
          "plan": {
            "expression": "[\"bronze\", \"silver\", \"gold\"]\n  .filter(i, i in\n    [{\n    \"bronze\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"bronze\",\n    \"silver\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"silver\",\n    \"gold\": has(auth.identity) &&auth.identity.metadata.annotations[\"secret.kuadrant.io/plan-id\"] == \"gold\",\n    }].map(m, m.filter(key, m[key]))[0])[0]"
          }
        }
      },
      "metrics": false,
      "priority": 0
    }
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % >....                                                                                                              
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: customers-individual

  limits:
    bronze:
      rates:
        - limit: 5
          window: 1m
      when:
        - predicate: auth.identity.plan == "bronze"
      counters:
        - expression: auth.identity.subscription_id

    silver:
      rates:
        - limit: 20
          window: 1m
      when:
        - predicate: auth.identity.plan == "silver"
      counters:
        - expression: auth.identity.subscription_id

    gold:
      rates:
        - limit: 100
          window: 1m
      when:
        - predicate: auth.identity.plan == "gold"
      counters:
        - expression: auth.identity.subscription_id

    global-api-protection:
      rates:
        - limit: 500
          window: 1m
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % test_endpoint() {
  local ENDPOINT="$1"
  local KEY="$2"
  local REQUESTS="$3"

  for i in $(seq 1 "$REQUESTS")
  do
    curl -sS \
      --max-time 5 \
      -o /dev/null \
      -w '%{http_code}\n' \
      "${BASE_URL}${ENDPOINT}" \
      -H "Authorization: Bearer ${KEY}"
  done | sort | uniq -c
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65

date

echo "=== SHARED - SILVER 01 ==="
test_endpoint /customers "$API_KEY" 25

echo "=== SHARED - SILVER 03 ==="
test_endpoint /customers "$API_KEY_2" 25

echo "=== SHARED - BRONZE ==="
test_endpoint /customers "$API_KEY_BRONZE" 10

date
ter  1 dez 2026 09:33:30 -03
=== SHARED - SILVER 01 ===
  20 200
   5 429
=== SHARED - SILVER 03 ===
  25 429
=== SHARED - BRONZE ===
   5 200
   5 429
ter  1 dez 2026 09:34:06 -03
raphaelmorsch@ramoreir-mac openbank-lab % oc get authpolicy customers-individual-auth \
  -n openbank-core -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-12-01T12:04:40Z",
      "message": "AuthPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-12-01T12:04:40Z",
      "message": "AuthPolicy has been successfully enforced",
      "reason": "Enforced",
      "status": "True",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy customers-individual-limits \
  -n openbank-core -o json | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-12-01T12:31:28Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-12-01T12:31:29Z",
      "message": "RateLimitPolicy has been successfully enforced",
      "reason": "Enforced",
      "status": "True",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 1
}
raphaelmorsch@ramoreir-mac openbank-lab % 