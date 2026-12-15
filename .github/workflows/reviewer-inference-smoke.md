---
description: Temporary fork-only test of gh-aw admission and inference after an Actions-token dispatch.
run-name: Fork reviewer inference smoke ${{ inputs.pr_number || 'dispatcher' }}
if: ${{ github.repository == 'PureWeen/aspnetcore' && github.ref == 'refs/heads/agentic-workflows' && github.event_name == 'workflow_dispatch' && github.actor == 'github-actions[bot]' && github.run_attempt == '1' && !inputs.aw_context && inputs.pr_number == '177' }}

on:
  workflow_dispatch:
    inputs:
      pr_number:
        type: string
      expected_head_sha:
        type: string
      dispatcher_run_id:
        type: string
  bots: [github-actions]
  reaction: none
  status-comment: false

permissions:
  contents: read
network:
  allowed: [defaults]
checkout: false
tools:
  github: false
environment: copilot-pat-pool
model: ${{ vars.REVIEW_V10_VALIDATION_MODEL }}
engine:
  id: copilot
  version: "1.0.103"
  env:
    COPILOT_GITHUB_TOKEN: ${{ secrets.COPILOT_PAT_2 }}
timeout-minutes: 8
max-ai-credits: 25
max-turns: 5
concurrency:
  job-discriminator: ${{ github.run_id }}

env:
  OTEL_EXPORTER_OTLP_ENDPOINT: ""
  OTEL_EXPORTER_OTLP_HEADERS: ""
  GH_AW_OTLP_ENDPOINTS: "[]"
  GH_AW_OTLP_IF_MISSING: ignore

safe-outputs:
  staged: true
  github-token: ${{ secrets.GITHUB_TOKEN }}
  activation-comments: false
  report-failed-jobs: false
  report-failure-as-issue: false
  report-incomplete:
    create-issue: false
  missing-tool:
    create-issue: false
  missing-data:
    create-issue: false
  noop:
    report-as-issue: false
  upload-artifact:
    max-uploads: 1
  threat-detection: false

jobs:
  verify_fixture:
    needs: [pre_activation]
    if: needs.pre_activation.outputs.activated == 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 3
    permissions:
      actions: read
      pull-requests: read
    outputs:
      head: ${{ steps.verify.outputs.head }}
    steps:
      - name: Verify the dispatcher and pinned Git object without a PR checkout
        id: verify
        env:
          GH_TOKEN: ${{ github.token }}
          DISPATCHER_RUN: ${{ inputs.dispatcher_run_id }}
          EXPECTED_HEAD: ${{ inputs.expected_head_sha }}
        run: |
          set -euo pipefail
          [[ "$DISPATCHER_RUN" =~ ^[1-9][0-9]{0,14}$ && "$EXPECTED_HEAD" =~ ^[0-9a-f]{40}$ ]]
          gh api "repos/$GITHUB_REPOSITORY/actions/runs/$DISPATCHER_RUN" |
            jq -e --arg sha "$GITHUB_SHA" --arg branch "$GITHUB_REF_NAME" \
              '.path == ".github/workflows/reviewer-inference-dispatch.yml" and .event == "workflow_dispatch" and .actor.login == "PureWeen" and .head_sha == $sha and .head_branch == $branch and .run_attempt == 1'
          gh api "repos/$GITHUB_REPOSITORY/pulls/177" |
            jq -e --arg sha "$EXPECTED_HEAD" --arg repo "$GITHUB_REPOSITORY" \
              '.state == "open" and .base.repo.full_name == $repo and .head.repo.full_name == $repo and .head.sha == $sha'
          git init --quiet .
          git fetch --no-tags --depth=1 https://github.com/PureWeen/aspnetcore.git refs/pull/177/head
          actual="$(git rev-parse --verify 'FETCH_HEAD^{commit}')"
          test "$actual" = "$EXPECTED_HEAD"
          echo "Verified PR #177 head $actual without checking out PR files."
          echo "head=$actual" >> "$GITHUB_OUTPUT"

  agent:
    needs: [verify_fixture]
    if: github.run_attempt == '1'
    timeout-minutes: 8
  safe_outputs:
    if: github.run_attempt == '1'
  conclusion:
    if: github.run_attempt == '1'
---

# Inference smoke

The trusted verifier fetched PR #177 as Git data. Its full head SHA is
`${{ needs.verify_fixture.outputs.head }}`.

Do not use the network, inspect PR files, or publish anything. Return the line
`INFERENCE_SMOKE_OK` followed by the verified SHA above. Do not call any tools.
