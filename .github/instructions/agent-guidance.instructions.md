---
description: Instructions for authoring and reviewing ASP.NET Core agent guidance
applyTo: ".github/copilot-instructions.md,.github/instructions/**/*.instructions.md,.github/skills/**/*.md,**/AGENTS.md,docs/*Guidance*.md"
---

# Agent guidance changes

State in one or two lines what concrete task the guidance helps an agent do.
Put each rule in the narrowest applicable path-scoped guidance file.

## Decide what belongs in Markdown

- Enforce rules with a compiler analyzer, build or CI check, or test whenever possible. Implement the check instead of adding prose.
- Add Markdown guidance only for:
  - Hidden repository invariants anchored to specific files or symbols.
  - Non-obvious companion files or paths, such as paired server and JavaScript wire contracts.
  - Concrete repository build, test, or coding workflows.
- Skip generic bug-hunting checklists and reminders about reasoning visible in a single file.
  If no enforceable rule or repository-specific fact would prevent a miss, bank it as an eval case for future models.

## Validate behavioral changes

- Compare the same cases before and after with the same inputs, model, and settings; change only the candidate guidance.
  Include clean controls to catch false positives and review the actual outputs.
- See the [code-review eval README](../../eng/skill-evals/code-review/README.md#beforeafter-guidance-experiments) for examples.
  [Skill-eval instructions](../../eng/skill-evals/AGENTS.md) are the source of truth for Vally tooling rules.
