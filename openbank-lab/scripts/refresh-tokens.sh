refresh_tokens() {
  TOKEN_FINTECH=$(get_token \
    fintech-payments "$KC_SECRET_FINTECH") || return 1

  TOKEN_AUDIT=$(get_token \
    audit-application "$KC_SECRET_AUDIT") || return 1

  TOKEN_ADMIN=$(get_token \
    banking-admin "$KC_SECRET_ADMIN") || return 1

  echo "All access tokens successfully renewed"
}