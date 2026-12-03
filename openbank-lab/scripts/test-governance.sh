test_governance() {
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