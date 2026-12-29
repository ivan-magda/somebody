# Choosing regression tests

- Name the mistake a user would notice. Skip a new test if an existing check already catches it.
- Put variations of one rule in a parameterized test. Check the resulting records, file contents or failing field.
- Keep distinct checks for ownership, interrupted writes and recovery. Before merging tests, verify that the same faults still make them fail.
- Keep subprocess launches and immediate file lock reacquisition in [ProcessTests](SomebodyTests/TestSupport.swift). They can interfere on macOS. Other suites can run in parallel.
