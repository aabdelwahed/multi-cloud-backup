# Validation status

Public edition v1.0: newly written wrapper and sanitized documentation based on the original multi-cloud lab. The original lab showed incremental backup runs across three providers, successful repository checks and an AWS restore drill. No original screenshots or credentials are distributed.

## Checks performed for this edition

- Bash syntax checks: wrapper and example configuration passed.
- AWS IAM policy template: JSON parsing passed (not a live IAM policy evaluation).
- Eight offline Python tests using a fake Restic executable: passed. Covered three-provider invocation, continuing after provider failure, retention dry-run, explicit prune confirmation, refusal to restore into an existing target, new restore target creation, insecure config rejection and single-provider initialization. The backup test also checks paths with spaces and isolation of sample provider environment variables.

Run the offline tests with `python3 tests/test_wrapper.py` (requires Python 3, Bash and Linux utilities). They do not exercise Restic's encryption, cloud APIs, actual restore contents, cloud IAM or the systemd timer. A real Restic binary and fresh cloud deployment were not tested for this public edition. Verify each provider, scheduler, retention and restore before relying on the project for important data.
