# Harness configuration for Pi coding agent (pi)
HARNESS_DESCRIPTION="Pi coding agent (@earendil-works/pi-coding-agent)"
HARNESS_LOGIN_CMD=()
HARNESS_RUN_CMD=(pi)
HARNESS_SECRET_ENVS=()
HARNESS_CREDENTIALS=(
    "OPENROUTER_API_KEY=OPENROUTER_API_KEY@openrouter.ai"
    "MISTRAL_API_KEY=MISTRAL_API_KEY@api.mistral.ai"
    "ANTHROPIC_API_KEY=ANTHROPIC_API_KEY@api.anthropic.com"
    "OPENAI_API_KEY=OPENAI_API_KEY@api.openai.com"
)
