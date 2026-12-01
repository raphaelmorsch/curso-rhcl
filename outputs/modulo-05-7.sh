raphaelmorsch@ramoreir-mac openbank-lab % oc get apikeys -n openbank-partners

oc get apikeyrequests -n openbank-core

oc get apikeyapprovals -n openbank-core
NAME                          APPROVED   API                           PLAN     USER    AGE
fintech-customers-lookup      True       openbank-customers-api-9175   silver   user2   3d5h
fintech-customers-lookup-02   True       openbank-customers-api-9175   silver   user2   2d22h
unapproved-bulk-export                   openbank-customers-api-9175   gold     user2   4m54s
NAME                                                     AGE
openbank-partners-fintech-customers-lookup-02-0b0dcfd7   2d22h
openbank-partners-fintech-customers-lookup-74749427      2d23h
openbank-partners-unapproved-bulk-export-3415b831        4m54s
NAME                                                              AGE
openbank-partners-fintech-customers-lookup-02-0b0dcfd7-approval   2d22h
openbank-partners-fintech-customers-lookup-74749427-approval      2d23h
openbank-partners-unapproved-bulk-export-3415b831-approval        102s
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get apikeyapprovals -n openbank-core \
  -o json | jq '.items[] | {
    name: .metadata.name,
    approved: .spec.approved,
    reason: .spec.reason,
    message: .spec.message,
    reviewedBy: .spec.reviewedBy,
    reviewedAt: .spec.reviewedAt
  }'
{
  "name": "openbank-partners-fintech-customers-lookup-02-0b0dcfd7-approval",
  "approved": true,
  "reason": "ApprovedByOwner",
  "message": "Approved",
  "reviewedBy": "user1",
  "reviewedAt": "2026-11-27T19:24:58Z"
}
{
  "name": "openbank-partners-fintech-customers-lookup-74749427-approval",
  "approved": true,
  "reason": "ApprovedByOwner",
  "message": "Approved",
  "reviewedBy": "user1",
  "reviewedAt": "2026-11-27T18:46:19Z"
}
{
  "name": "openbank-partners-unapproved-bulk-export-3415b831-approval",
  "approved": false,
  "reason": "DeniedByOwner",
  "message": "Access denied. Bulk customer data export is outside the approved scope of this API. Please contact the Core Banking Team to discuss an appropriate data integration strategy.",
  "reviewedBy": "user1",
  "reviewedAt": "2026-11-30T17:57:20Z"
}
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get secrets -n kuadrant-system \
  -l 'devportal.kuadrant.io/apikey=unapproved-bulk-export,devportal.kuadrant.io/apikey-namespace=openbank-partners,devportal.kuadrant.io/enforcement=true'
No resources found in kuadrant-system namespace.
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY_2}"
HTTP/1.1 200 OK
date: Mon, 30 Nov 2026 17:59:53 GMT
server: uvicorn
content-length: 222
content-type: application/json
x-request-id: 8a75f9ee-ac37-472a-b102-c3a8823abd11
x-api-version: 1.0.0
x-backend: customers-api-5f667f4d5b-jkdg4
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

[{"id":"C001","name":"Maria Silva","segment":"premium","status":"active"},{"id":"C002","name":"Joao Santos","segment":"standard","status":"active"},{"id":"C003","name":"Ana Costa","segment":"standard","status":"inactive"}]%                                                                                           raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % oc get secrets -n kuadrant-system \
  -l 'devportal.kuadrant.io/apikey=fintech-customers-lookup-02,devportal.kuadrant.io/apikey-namespace=openbank-partners,devportal.kuadrant.io/enforcement=true' \
  -w

^C%                                                                                                                                                          raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY_2}"
HTTP/1.1 401 Unauthorized
www-authenticate: Bearer realm="api-key"
x-ext-auth-reason: the API Key provided is invalid
date: Mon, 30 Nov 2026 18:01:13 GMT
content-length: 0
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % curl -i "${BASE_URL}/customers" \
  -H "Authorization: Bearer ${API_KEY}"
HTTP/1.1 200 OK
date: Mon, 30 Nov 2026 18:01:22 GMT
server: uvicorn
content-length: 222
content-type: application/json
x-request-id: e3f624bd-bdd2-4056-a982-5a65430d88ef
x-api-version: 1.0.0
x-backend: customers-api-5f667f4d5b-jkdg4
set-cookie: e6da8c912891ac030d54ac847ed5df3f=6be7eb068238ad948fc94b76876bb92d; path=/; HttpOnly; Secure; SameSite=None

[{"id":"C001","name":"Maria Silva","segment":"premium","status":"active"},{"id":"C002","name":"Joao Santos","segment":"standard","status":"active"},{"id":"C003","name":"Ana Costa","segment":"standard","status":"inactive"}]%                                                                                           raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
raphaelmorsch@ramoreir-mac openbank-lab % 
