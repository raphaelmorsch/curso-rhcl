test_payment() {
  local LABEL="$1"
  local TOKEN="$2"

  printf "%-45s" "$LABEL"

  if [ -n "$TOKEN" ]; then
    curl -sS --max-time 10 \
      -X POST "${BASE_URL}/payments" \
      -H 'Content-Type: application/json' \
      -H "Authorization: Bearer ${TOKEN}" \
      -d '{
        "account_id": "A001",
        "amount": 100,
        "currency": "BRL"
      }' \
      -o /dev/null \
      -w 'HTTP %{http_code}\n'
  else
    curl -sS --max-time 10 \
      -X POST "${BASE_URL}/payments" \
      -H 'Content-Type: application/json' \
      -d '{
        "account_id": "A001",
        "amount": 100,
        "currency": "BRL"
      }' \
      -o /dev/null \
      -w 'HTTP %{http_code}\n'
  fi
}