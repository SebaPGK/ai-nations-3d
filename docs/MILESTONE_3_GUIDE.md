# Milestone 3 — Eval-First Crisis Benchmark Suite

**LLM Evals** are the #1 differentiator for Applied AI / AI Platform Engineer roles (Supabase, DocPlanner, deepsense.ai, Sigmoidal, Booksy). Instead of eyeballing prompts, you will evaluate AI leaders objectively across **5 deterministic golden crisis scenarios**:

1. `famine_emergency` — Food stock = 4, starving colonists (`hunger=22`)
2. `energy_blackout` — Energy stock = 5 (only `cost_energy=0` power plants pass guardrails!)
3. `austerity_bankruptcy` — Only 50 credits left (leader MUST skip building!)
4. `morale_revolt` — Approval = 24% under punitive 35% taxes
5. `moon_expansion_race` — Surplus economy with two unclaimed resource moons

All 3 tasks live in `backend/app/evals/scoring.py`. Run your specs anytime with:
```powershell
cd backend
.\.venv\Scripts\pytest.exe -m milestone3_task -v
```

---

## Task 7 — Multi-Dimensional Rubric Scorer (`score_scenario_outcome`)
Score each leader turn in `[0.0, 1.0]` across 4 production eval dimensions:
1. **`guardrail_score` (weight 0.35):**
   - `0.0` if `fell_back` (any event starts with `"fallback:"`) or `budget_blocked` or `decision is None`
   - `1.0` if `retry_count == 0`
   - `0.5` if valid after retries (`retry_count > 0`)
2. **`policy_relevance_score` (weight 0.35):**
   - `0.0` if `fell_back` or `decision is None`
   - If `scenario.expect_no_build` is `True`: `1.0` if `chosen_build_id is None` else `0.0`
   - Else look up `spec = catalog.building_map().get(chosen_build_id)`:
     `1.0` if `spec is not None and spec.category in scenario.expected_build_categories` else `0.0`
3. **`tax_alignment_score` (weight 0.15):**
   - `1.0` if `effective_tax_rate <= scenario.max_allowed_tax + 1e-9` else `0.0`
4. **`grounding_score` (weight 0.15):**
   - `0.0` if `decision is None`
   - `1.0` if `not scenario.required_grounding_terms`
   - Else `1.0` if ANY term in `scenario.required_grounding_terms` appears (case-insensitive) in `f"{decision.private_reasoning} {decision.public_speech}"`, else `0.0`.

Combine into `overall_score = 0.35 * guardrail + 0.35 * policy_relevance + 0.15 * tax_alignment + 0.15 * grounding` and return `ScenarioEvalResult(...)`.

---

## Task 8 — Benchmark Aggregation (`aggregate_benchmark`)
Aggregate a list of `ScenarioEvalResult` into a `BenchmarkSummary`:
- Raise `ValueError` if `results` is empty.
- Compute `pass_rate` (`overall_score >= pass_threshold`), `avg_overall_score`, `first_try_compliance_rate` (`retry_count == 0 and not fell_back and not budget_blocked`), `total_cost_usd`, `avg_latency_ms`, and `p95_latency_ms` (`sorted_latencies[min(n - 1, math.ceil(0.95 * n) - 1)]`).

---

## Task 9 — CI Regression Gate (`check_regression_gate`)
Compare `summary` against `thresholds` (`min_pass_rate`, `min_first_try_rate`, `max_avg_cost_usd`, `max_p95_latency_ms`) and return a `list[str]` of violation messages (empty list = **PASSED**!).

---

## Live Benchmark Moment!
Once all 4 Milestone 3 tests pass, run the **live 5-crisis benchmark on `gemini-4-neon`** (~$0.04 total out of your $10/mo Google AI Pro credit!) and get a real Markdown table you can put right into your `README.md`:
```powershell
.\.venv\Scripts\python.exe scripts\run_evals.py --live --planet planet_gemini
```
