raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/governance/corporate-policy.yaml
apiVersion: kuadrant.io/v1
kind: RateLimitPolicy
metadata:
  name: corporate-governance
  namespace: openbank-gateway
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: Gateway
    name: openbank-governance
  defaults:
    strategy: atomic
    limits:
      corporate-limit:
        rates:
          - limit: 5
            window: 1m
EOF

oc apply -f manifests/governance/corporate-policy.yaml
ratelimitpolicy.kuadrant.io/corporate-governance created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % cat <<'EOF' > manifests/governance/developer-policy.yaml
apiVersion: kuadrant.io/v1
kind: RateLimitPolicy
metadata:
  name: legacy-developer
  namespace: openbank-core
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: legacy-governance
  limits:
    corporate-limit:
      rates:
        - limit: 15
          window: 1m
    application-protection:
      rates:
        - limit: 100
          window: 1m
EOF

oc apply -f manifests/governance/developer-policy.yaml
ratelimitpolicy.kuadrant.io/legacy-developer created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % test_governance() {
  local REQUESTS="$1"

  oc exec -n openbank-partners openbank-client -- \
    sh -c '
      for i in $(seq 1 "$1"); do
        curl -sS --max-time 5 \
          -H "Host: governance.openbank.test" \
          -o /dev/null \
          -w "%{http_code}\n" \
          "$2/legacy"
      done
    ' sh "$REQUESTS" "$GOV_URL" \
    | sort | uniq -c
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65

test_governance 20
error: cannot exec into a container in a completed pod; current phase is Failed
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get -n openbank-partners pod/openbank-client -o wide
NAME              READY   STATUS                   RESTARTS   AGE     IP       NODE                     NOMINATED NODE   READINESS GATES
openbank-client   0/1     ContainerStatusUnknown   1          7d22h   <none>   worker-cluster-mbh58-1   <none>           <none>
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc -n openbank-partners delete pod/openbank-client 
pod "openbank-client" deleted
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65                                               

test_governance 20
Error from server (NotFound): pods "openbank-client" not found
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get -n openbank-partners pod/openbank-client -o wide
Error from server (NotFound): pods "openbank-client" not found
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc run openbank-client \                                    
  -n openbank-partners \              
  --image=registry.access.redhat.com/ubi9/ubi-minimal:latest \          
  --restart=Never \
  --command -- sleep infinity
Warning: would violate PodSecurity "restricted:latest": allowPrivilegeEscalation != false (container "openbank-client" must set securityContext.allowPrivilegeEscalation=false), unrestricted capabilities (container "openbank-client" must set securityContext.capabilities.drop=["ALL"]), runAsNonRoot != true (pod or container "openbank-client" must set securityContext.runAsNonRoot=true), seccompProfile (pod or container "openbank-client" must set securityContext.seccompProfile.type to "RuntimeDefault" or "Localhost")
pod/openbank-client created
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get -n openbank-partners pod/openbank-client -o wide
NAME              READY   STATUS    RESTARTS   AGE   IP            NODE                     NOMINATED NODE   READINESS GATES
openbank-client   1/1     Running   0          8s    10.133.2.16   worker-cluster-mbh58-2   <none>           <none>
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % sleep 65                                               

test_governance 20
  15 200
   5 429
raphaelmorsch@ramoreir-mac openbank-lab % oc patch ratelimitpolicy corporate-governance \
  -n openbank-gateway \
  --type=merge \
  -p '{
    "spec": {
      "defaults": null,
      "overrides": {
        "strategy": "merge",
        "limits": {
          "corporate-limit": {
            "rates": [
              {
                "limit": 5,
                "window": "1m"
              }
            ]
          }
        }
      }
    }
  }'
ratelimitpolicy.kuadrant.io/corporate-governance patched
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy corporate-governance \
  -n openbank-gateway -o json \
  | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-12-03T17:12:53Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-12-03T18:18:20Z",
      "message": "RateLimitPolicy has been successfully enforced",
      "reason": "Enforced",
      "status": "True",
      "type": "Enforced"
    }
  ],
  "observedGeneration": 2
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get ratelimitpolicy legacy-developer \
  -n openbank-core -o json \
  | jq '.status'
{
  "conditions": [
    {
      "lastTransitionTime": "2026-12-03T17:24:39Z",
      "message": "RateLimitPolicy has been accepted",
      "reason": "Accepted",
      "status": "True",
      "type": "Accepted"
    },
    {
      "lastTransitionTime": "2026-12-03T18:18:20Z",
      "message": "RateLimitPolicy has been partially enforced",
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

test_governance 20
   5 200
  15 429
raphaelmorsch@ramoreir-mac openbank-lab % 