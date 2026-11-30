raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/policies/customers-auth.yaml
apiVersion: kuadrant.io/v1
kind: AuthPolicy
metadata:
  name: customers-auth
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: customers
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
              devportal.kuadrant.io/apiproduct: openbank-customers
        credentials:
          authorizationHeader:
            prefix: Bearer
EOF
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply --dry-run=server \
  -f manifests/policies/customers-auth.yaml
authpolicy.kuadrant.io/customers-auth configured (server dry run)
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc apply -f manifests/policies/customers-auth.yaml
authpolicy.kuadrant.io/customers-auth configured
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc wait authpolicy/customers-auth \
  -n openbank-core \
  --for=condition=Enforced \
  --timeout=120s
authpolicy.kuadrant.io/customers-auth condition met
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authpolicy customers-auth \
  -n openbank-core -o json \
  | jq '.status.conditions'
[
  {
    "lastTransitionTime": "2026-11-27T12:20:40Z",
    "message": "AuthPolicy has been accepted",
    "reason": "Accepted",
    "status": "True",
    "type": "Accepted"
  },
  {
    "lastTransitionTime": "2026-11-27T18:26:44Z",
    "message": "AuthPolicy has been successfully enforced",
    "reason": "Enforced",
    "status": "True",
    "type": "Enforced"
  }
]
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers"
HTTP/1.1 401 Unauthorized
www-authenticate: Bearer realm="api-key"
x-ext-auth-reason: credential not found
date: Fri, 27 Nov 2026 18:27:22 GMT
content-length: 0
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H 'Authorization: Bearer invalid-key'
HTTP/1.1 401 Unauthorized
www-authenticate: Bearer realm="api-key"
x-ext-auth-reason: the API Key provided is invalid
date: Fri, 27 Nov 2026 18:27:33 GMT
content-length: 0
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS -o /dev/null \
  -w 'HTTP %{http_code}\n' \
  "${BASE_URL}/documentation/customers/openapi.json"
HTTP 200
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS -o /dev/null \
  -w 'HTTP %{http_code}\n' \
  "${BASE_URL}/accounts"
HTTP 200
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproducts -n openbank-core
NAME                          AGE
openbank-customers-api-9175   20h
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % export PRODUCT_NAME=$(oc get apiproducts \
  -n openbank-core -o json | jq -r '
  .items[] |
  select(.spec.targetRef.name == "customers") |
  .metadata.name
')

echo "$PRODUCT_NAME"
openbank-customers-api-9175
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproducts -n openbank-core
NAME                          AGE
openbank-customers-api-9175   21h
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % export PRODUCT_NAME=$(oc get apiproducts \
  -n openbank-core -o json | jq -r '
  .items[] |
  select(.spec.targetRef.name == "customers") |
  .metadata.name
')

echo "$PRODUCT_NAME"
openbank-customers-api-9175
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc patch authpolicy customers-auth \
  -n openbank-core \
  --type=merge \
  -p "$(jq -n --arg product "$PRODUCT_NAME" '{
    spec: {
      rules: {
        authentication: {
          "api-key": {
            apiKey: {
              selector: {
                matchLabels: {
                  "devportal.kuadrant.io/apiproduct": $product
                }
              }
            }
          }
        }
      }
    }
  }')"
authpolicy.kuadrant.io/customers-auth patched
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproduct "$PRODUCT_NAME" \
  -n openbank-core \
  -o json | jq '{
    name: .metadata.name,
    spec: .spec,
    status: .status
  }'
{
  "name": "openbank-customers-api-9175",
  "spec": {
    "approvalMode": "manual",
    "description": "Provides access to fictional OpenBank customer information, including customer identification, account segment and registration status. Intended for authorized partner applications.",
    "displayName": "OpenBank Customers API",
    "documentation": {
      "openAPISpecURL": "https://api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io/documentation/customers/openapi.json"
    },
    "publishStatus": "Published",
    "tags": [],
    "targetRef": {
      "group": "gateway.networking.k8s.io",
      "kind": "HTTPRoute",
      "name": "customers"
    },
    "version": "1.0.0"
  },
  "status": {
    "conditions": [
      {
        "lastTransitionTime": "2026-11-27T12:25:20Z",
        "message": "Discovered PlanPolicy customers-plans targeting HTTPRoute customers",
        "reason": "Found",
        "status": "True",
        "type": "PlanPolicyDiscovered"
      },
      {
        "lastTransitionTime": "2026-11-27T18:44:28Z",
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
    "discoveredAuthScheme": {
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
    "discoveredPlans": [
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
    ],
    "observedGeneration": 1,
    "openapi": {
      "lastSyncTime": "2026-11-26T21:33:20Z",
      "maxSizeUsed": 512000,
      "raw": "{\"openapi\":\"3.1.0\",\"info\":{\"title\":\"OpenBank Customers API\",\"description\":\"OpenBank training environment. All banking data is fictional.\",\"contact\":{\"name\":\"OpenBank API Team\"},\"version\":\"1.0.0\"},\"paths\":{\"/healthz\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Health\",\"operationId\":\"health_healthz_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/readyz\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Ready\",\"operationId\":\"ready_readyz_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/info\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Info\",\"operationId\":\"info_info_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/customers\":{\"get\":{\"tags\":[\"Customers\"],\"summary\":\"List Customers\",\"operationId\":\"list_customers_customers_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/customers/{customer_id}\":{\"get\":{\"tags\":[\"Customers\"],\"summary\":\"Get Customer\",\"operationId\":\"get_customer_customers__customer_id__get\",\"parameters\":[{\"name\":\"customer_id\",\"in\":\"path\",\"required\":true,\"schema\":{\"type\":\"string\",\"title\":\"Customer Id\"}}],\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}},\"422\":{\"description\":\"Validation Error\",\"content\":{\"application/json\":{\"schema\":{\"$ref\":\"#/components/schemas/HTTPValidationError\"}}}}}}}},\"components\":{\"schemas\":{\"HTTPValidationError\":{\"properties\":{\"detail\":{\"items\":{\"$ref\":\"#/components/schemas/ValidationError\"},\"type\":\"array\",\"title\":\"Detail\"}},\"type\":\"object\",\"title\":\"HTTPValidationError\"},\"ValidationError\":{\"properties\":{\"loc\":{\"items\":{\"anyOf\":[{\"type\":\"string\"},{\"type\":\"integer\"}]},\"type\":\"array\",\"title\":\"Location\"},\"msg\":{\"type\":\"string\",\"title\":\"Message\"},\"type\":{\"type\":\"string\",\"title\":\"Error Type\"}},\"type\":\"object\",\"required\":[\"loc\",\"msg\",\"type\"],\"title\":\"ValidationError\"}}}}"
    }
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproduct "$PRODUCT_NAME" \
  -n openbank-core -o json \
  | jq '.status.conditions, .status.discoveredPlans'
[
  {
    "lastTransitionTime": "2026-11-27T12:25:20Z",
    "message": "Discovered PlanPolicy customers-plans targeting HTTPRoute customers",
    "reason": "Found",
    "status": "True",
    "type": "PlanPolicyDiscovered"
  },
  {
    "lastTransitionTime": "2026-11-27T18:44:28Z",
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
]
[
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
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apikeys -n openbank-partners

oc get apikeyrequests -n openbank-core

oc get apikeyapprovals -n openbank-core
NAME                       APPROVED   API                           PLAN     USER    AGE
fintech-customers-lookup              openbank-customers-api-9175   silver   user2   6h10m
NAME                                                  AGE
openbank-partners-fintech-customers-lookup-74749427   72s
No resources found in openbank-core namespace.
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apikeys -n openbank-partners \
  -o json | jq '.items[] | {
    name: .metadata.name,
    product: .spec.apiProductRef,
    plan: .spec.planTier,
    secretRef: .spec.secretRef,
    conditions: .status.conditions
  }'
{
  "name": "fintech-customers-lookup",
  "product": {
    "name": "openbank-customers-api-9175",
    "namespace": "openbank-core"
  },
  "plan": "silver",
  "secretRef": {
    "name": "fintech-customers-lookup-secret"
  },
  "conditions": [
    {
      "lastTransitionTime": "2026-11-27T18:44:28Z",
      "message": "API key request is awaiting approval",
      "observedGeneration": 1,
      "reason": "AwaitingApproval",
      "status": "True",
      "type": "Pending"
    }
  ]
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get secrets -n kuadrant-system \
  --show-labels | grep -Ei 'apikey|devportal|customers'
devportal-openbank-partners-fintech-customers-lookup-74749427   Opaque                    1      10s    authorino.kuadrant.io/managed-by=authorino,devportal.kuadrant.io/apikey-namespace=openbank-partners,devportal.kuadrant.io/apikey=fintech-customers-lookup,devportal.kuadrant.io/apiproduct-namespace=openbank-core,devportal.kuadrant.io/apiproduct=openbank-customers-api-9175,devportal.kuadrant.io/enforcement=true,kuadrant.io/apikey=true
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get secrets -n kuadrant-system -o json \
  | jq '.items[] |
    select(
      .metadata.labels["devportal.kuadrant.io/enforcement"]
      == "true"
    ) |
    {
      name: .metadata.name,
      labels: .metadata.labels
    }'
{
  "name": "devportal-openbank-partners-fintech-customers-lookup-74749427",
  "labels": {
    "authorino.kuadrant.io/managed-by": "authorino",
    "devportal.kuadrant.io/apikey": "fintech-customers-lookup",
    "devportal.kuadrant.io/apikey-namespace": "openbank-partners",
    "devportal.kuadrant.io/apiproduct": "openbank-customers-api-9175",
    "devportal.kuadrant.io/apiproduct-namespace": "openbank-core",
    "devportal.kuadrant.io/enforcement": "true",
    "kuadrant.io/apikey": "true"
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get authpolicy customers-auth \
  -n openbank-core -o json | jq '.status.conditions'
[
  {
    "lastTransitionTime": "2026-11-27T12:20:40Z",
    "message": "AuthPolicy has been accepted",
    "reason": "Accepted",
    "status": "True",
    "type": "Accepted"
  },
  {
    "lastTransitionTime": "2026-11-27T18:44:28Z",
    "message": "AuthPolicy has been successfully enforced",
    "reason": "Enforced",
    "status": "True",
    "type": "Enforced"
  }
]
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apiproducts -n openbank-core \
  -o json | jq '.items[] | {
    name: .metadata.name,
    status: .status
  }'
{
  "name": "openbank-customers-api-9175",
  "status": {
    "conditions": [
      {
        "lastTransitionTime": "2026-11-27T12:25:20Z",
        "message": "Discovered PlanPolicy customers-plans targeting HTTPRoute customers",
        "reason": "Found",
        "status": "True",
        "type": "PlanPolicyDiscovered"
      },
      {
        "lastTransitionTime": "2026-11-27T18:44:28Z",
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
    "discoveredAuthScheme": {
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
    "discoveredPlans": [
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
    ],
    "observedGeneration": 1,
    "openapi": {
      "lastSyncTime": "2026-11-26T21:33:20Z",
      "maxSizeUsed": 512000,
      "raw": "{\"openapi\":\"3.1.0\",\"info\":{\"title\":\"OpenBank Customers API\",\"description\":\"OpenBank training environment. All banking data is fictional.\",\"contact\":{\"name\":\"OpenBank API Team\"},\"version\":\"1.0.0\"},\"paths\":{\"/healthz\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Health\",\"operationId\":\"health_healthz_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/readyz\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Ready\",\"operationId\":\"ready_readyz_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/info\":{\"get\":{\"tags\":[\"Operations\"],\"summary\":\"Info\",\"operationId\":\"info_info_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/customers\":{\"get\":{\"tags\":[\"Customers\"],\"summary\":\"List Customers\",\"operationId\":\"list_customers_customers_get\",\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}}}}},\"/customers/{customer_id}\":{\"get\":{\"tags\":[\"Customers\"],\"summary\":\"Get Customer\",\"operationId\":\"get_customer_customers__customer_id__get\",\"parameters\":[{\"name\":\"customer_id\",\"in\":\"path\",\"required\":true,\"schema\":{\"type\":\"string\",\"title\":\"Customer Id\"}}],\"responses\":{\"200\":{\"description\":\"Successful Response\",\"content\":{\"application/json\":{\"schema\":{}}}},\"422\":{\"description\":\"Validation Error\",\"content\":{\"application/json\":{\"schema\":{\"$ref\":\"#/components/schemas/HTTPValidationError\"}}}}}}}},\"components\":{\"schemas\":{\"HTTPValidationError\":{\"properties\":{\"detail\":{\"items\":{\"$ref\":\"#/components/schemas/ValidationError\"},\"type\":\"array\",\"title\":\"Detail\"}},\"type\":\"object\",\"title\":\"HTTPValidationError\"},\"ValidationError\":{\"properties\":{\"loc\":{\"items\":{\"anyOf\":[{\"type\":\"string\"},{\"type\":\"integer\"}]},\"type\":\"array\",\"title\":\"Location\"},\"msg\":{\"type\":\"string\",\"title\":\"Message\"},\"type\":{\"type\":\"string\",\"title\":\"Error Type\"}},\"type\":\"object\",\"required\":[\"loc\",\"msg\",\"type\"],\"title\":\"ValidationError\"}}}}"
    }
  }
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apikeys -n openbank-partners
oc get apikeyrequests -n openbank-core
oc get apikeyapprovals -n openbank-core
NAME                       APPROVED   API                           PLAN     USER    AGE
fintech-customers-lookup   True       openbank-customers-api-9175   silver   user2   6h19m
NAME                                                  AGE
openbank-partners-fintech-customers-lookup-74749427   9m48s
NAME                                                           AGE
openbank-partners-fintech-customers-lookup-74749427-approval   7m57s
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get secrets -n kuadrant-system \
  --show-labels | grep -Ei 'apikey|devportal|customers'
devportal-openbank-partners-fintech-customers-lookup-74749427   Opaque                    1      8m2s   authorino.kuadrant.io/managed-by=authorino,devportal.kuadrant.io/apikey-namespace=openbank-partners,devportal.kuadrant.io/apikey=fintech-customers-lookup,devportal.kuadrant.io/apiproduct-namespace=openbank-core,devportal.kuadrant.io/apiproduct=openbank-customers-api-9175,devportal.kuadrant.io/enforcement=true,kuadrant.io/apikey=true
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % export BASE_URL=https://api-openbank.apps.cluster-mbh58.dyn.redhatworkshops.io

export PRODUCT_NAME=openbank-customers-api-9175

export APIKEY_NAME=fintech-customers-lookup

export OWNER_NS=openbank-core

export CONSUMER_NS=openbank-partners
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers"
HTTP/1.1 401 Unauthorized
www-authenticate: Bearer realm="api-key"
x-ext-auth-reason: credential not found
date: Fri, 27 Nov 2026 18:58:19 GMT
content-length: 0
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H 'Authorization: Bearer invalid-openbank-key'
HTTP/1.1 401 Unauthorized
www-authenticate: Bearer realm="api-key"
x-ext-auth-reason: the API Key provided is invalid
date: Fri, 27 Nov 2026 18:58:26 GMT
content-length: 0
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

raphaelmorsch@ramoreir-mac openbank-lab % read -s "API_KEY?Enter your OpenBank API Key: "
echo
Enter your OpenBank API Key: 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY}"
HTTP/1.1 200 OK
date: Fri, 27 Nov 2026 18:59:05 GMT
server: uvicorn
content-length: 222
content-type: application/json
x-request-id: 741c6b0c-e33b-4ee3-bae8-bc6c03db2562
x-api-version: 1.0.0
x-backend: customers-api-5f667f4d5b-jkdg4
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

[{"id":"C001","name":"Maria Silva","segment":"premium","status":"active"},{"id":"C002","name":"Joao Santos","segment":"standard","status":"active"},{"id":"C003","name":"Ana Costa","segment":"standard","status":"inactive"}]%                                                                                           raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -sS "${BASE_URL}/customers/C001" \
  -H "Authorization: Bearer ${API_KEY}" | jq
{
  "id": "C001",
  "name": "Maria Silva",
  "segment": "premium",
  "status": "active"
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
