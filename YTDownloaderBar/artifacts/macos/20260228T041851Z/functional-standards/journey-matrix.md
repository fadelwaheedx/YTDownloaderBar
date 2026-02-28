# Journey Matrix (P0/P1/P2)

| Journey ID | Priority | Gate IDs | Journey Description | Primary Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| J-P0-001 | P0 | FG-001, FG-003 | Launch app shell, status/menu access, and core navigation availability. | `testing-execution/full-v2.xcresult` + `testing-execution/unit-v2-summary.json` | PASS |
| J-P0-002 | P0 | FG-002, FG-005 | Start/cancel/download flow, queue controls, and safe validation behavior. | `testing-execution/full-v2.xcresult` + isolated reruns (`ui-v2-isolated-*.xcresult`) | PASS |
| J-P0-003 | P0 | FG-004, FG-006 | Missing-tools remediation and accessibility/name/status behavior in primary controls. | `testing-execution/unit-v2.xcresult` + `testing-execution/full-v2.xcresult` | PASS |
| J-P1-001 | P1 | FG-101, FG-102 | Prompt/recovery and network disruption/retry behavior remain coherent. | `testing-execution/unit-v2.xcresult` | PASS |
| J-P1-002 | P1 | FG-103, FG-104 | UI/navigation continuity and relaunch/resume continuity after interruption. | `testing-execution/unit-v2.xcresult` + `testing-execution/full-v2.xcresult` | PASS |
| J-P2-001 | P2 | FG-201, FG-202, FG-203 | Multi-display/popover/accessibility-variant secondary flows under host automation constraints. | `testing-execution/ui-v2.xcresult` | WAIVED |
