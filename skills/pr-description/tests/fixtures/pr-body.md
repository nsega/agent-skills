## Why
The export job retried a failed upload forever, so one bad file blocked the whole queue.

## What
- Cap upload retries at three, then mark the file as failed and move on.
- Log the file name and the last error when a file is marked as failed.
- Add a test that feeds the job one file that always fails.

## Verification
- `make test`: 48 passed, 0 failed.
- `go test ./export -run TestRetryCap`: before, the test timed out after 30s. After, it passes in 0.2s.

Merge risk: two-way door, blast radius: exports
