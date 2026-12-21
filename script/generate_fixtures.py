"""Generate the reference fixtures in spec/fixtures from weightipy.

Run with `rake fixtures`. Every case is synthetic and seeded, so the output is
reproducible. Each fixture holds the input and what weightipy returned for it;
the specs check that Counterweight returns the same.

Targets are stored as lists of pairs, not objects, so that category codes keep
their type (JSON object keys are always strings).
"""

import contextlib
import io
import json
import random
from pathlib import Path

import numpy as np
import pandas as pd
import weightipy as wp

FIXTURES = Path(__file__).resolve().parent.parent / "spec" / "fixtures"
GROUP = "group"


def sample(seed, size, variables, missing=0.0):
    """Rows drawn from `variables`: {column: {code: sampling weight}}."""
    rng = random.Random(seed)
    rows = []
    for i in range(size):
        row = {"id": i + 1}
        for column, distribution in variables.items():
            if rng.random() < missing:
                continue
            codes = list(distribution.keys())
            row[column] = rng.choices(codes, weights=list(distribution.values()))[0]
        rows.append(row)
    return rows


def run(name, rows, targets, report=True, error=None, **rim_params):
    """`error` names the failure weightipy is expected to end in, if any."""
    scheme = wp.Rim("scheme", verbose=report, **rim_params)
    case = {
        "name": name,
        "weightipy_version": wp.__version__,
        "rim_params": rim_params,
        "targets": [[column, [[code, share] for code, share in shares.items()]]
                    for target in targets for column, shares in target.items()],
        "rows": rows,
    }
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            scheme.set_targets(targets=targets, group_name=GROUP)
            weighted = wp.weight_dataframe(df=pd.DataFrame(rows), scheme=scheme, weight_column="weight")
            summary = scheme.report()[GROUP]["summary"].to_dict() if report else None
        case["expected"] = {"weights": [float(w) for w in weighted["weight"]]}
        if report:
            case["expected"]["report"] = {label: float(value) for label, value in summary.items()}
        if error:
            raise AssertionError(f"{name}: weightipy was expected to fail ({error})")
    except AssertionError:
        raise
    except Exception as failure:
        if not error:
            raise
        case["expected"] = {"error": error, "message": f"{type(failure).__name__}: {failure}"}

    path = FIXTURES / f"{name}.json"
    path.write_text(json.dumps(case, indent=1) + "\n")
    outcome = "error" if "error" in case["expected"] else "ok"
    print(f"{name}: {len(rows)} rows, {outcome}")


GENDER = {"male": 60, "female": 40}
AGE = {"18-34": 50, "35-49": 30, "50+": 20}
REGION = {"north": 10, "south": 40, "east": 25, "west": 25}

GENDER_TARGET = {"gender": {"male": 49.0, "female": 51.0}}
AGE_TARGET = {"age": {"18-34": 30.0, "35-49": 40.0, "50+": 30.0}}
REGION_TARGET = {"region": {"north": 25.0, "south": 25.0, "east": 25.0, "west": 25.0}}

INTEGER_CODES = {"q1": {1: 70, 2: 30}, "q2": {10: 20, 20: 30, 30: 50}}
INTEGER_TARGETS = [{"q1": {1: 50.0, 2: 50.0}}, {"q2": {10: 33.0, 20: 33.0, 30: 34.0}}]


def numpy_sums():
    """Reference sums for PairwiseSum, as hex floats to keep every bit."""
    rng = random.Random(7)
    cases = []
    for size in [*range(1, 20), 127, 128, 129, 255, 256, 257, 1000, 4097]:
        values = [rng.uniform(0, 5) * 10 ** rng.randint(-8, 3) for _ in range(size)]
        cases.append({"values": [value.hex() for value in values],
                      "sum": float(np.sum(np.array(values))).hex()})
    (FIXTURES / "numpy").mkdir(parents=True, exist_ok=True)
    (FIXTURES / "numpy" / "sums.json").write_text(json.dumps(cases) + "\n")
    print(f"numpy sums: {len(cases)} arrays")


def main():
    numpy_sums()

    run("two_variables", sample(1, 300, {"gender": GENDER, "age": AGE}),
        [GENDER_TARGET, AGE_TARGET])

    run("three_variables", sample(2, 500, {"gender": GENDER, "age": AGE, "region": REGION}),
        [GENDER_TARGET, AGE_TARGET, REGION_TARGET])

    run("integer_codes", sample(3, 300, INTEGER_CODES), INTEGER_TARGETS)

    # The exact payload shape Sumo receives from poll&roll: string column names,
    # a code with a target but no respondent, default cap of 4.
    run("sumo_readme_example",
        [{"interview_id": 1, "346": 680, "345": 678}, {"interview_id": 2, "346": 681, "345": 679}],
        [{"345": {678: 49.0, 679: 51.0}}, {"346": {680: 30.0, 681: 40.0, 682: 30.0}}],
        cap=4.0)

    skewed = sample(4, 400, {"gender": {"male": 90, "female": 10}, "age": {"18-34": 80, "35-49": 15, "50+": 5}})
    for name, params in {"skewed_without_cap": {}, "skewed_cap_4": {"cap": 4.0}, "skewed_cap_2": {"cap": 2.0},
                         "skewed_cap_1_2": {"cap": 1.2}, "max_iterations_reached": {"max_iterations": 3}}.items():
        run(name, skewed, [GENDER_TARGET, AGE_TARGET], **params)

    run("missing_answers", sample(5, 300, {"gender": GENDER, "age": AGE}, missing=0.1),
        [GENDER_TARGET, AGE_TARGET], cap=4.0)

    # Missing answers turn an integer column into floats in pandas.
    run("missing_answers_integer_codes", sample(6, 300, INTEGER_CODES, missing=0.1), INTEGER_TARGETS, cap=4.0)

    run("code_without_respondents", sample(7, 300, {"gender": GENDER, "age": {"18-34": 60, "35-49": 40}}),
        [GENDER_TARGET, AGE_TARGET])

    run("code_without_target",
        sample(8, 300, {"gender": {"male": 55, "female": 40, "other": 5}, "age": AGE}),
        [GENDER_TARGET, AGE_TARGET], cap=4.0)

    run("zero_target", sample(9, 300, {"gender": GENDER, "age": AGE}),
        [GENDER_TARGET, {"age": {"18-34": 45.0, "35-49": 55.0, "50+": 0.0}}])

    # weightipy cannot build its report for a single variable (it fails on a
    # pivot table), so these two cases only compare the weights.
    run("single_variable", sample(13, 200, {"gender": GENDER}), [GENDER_TARGET], report=False)
    run("already_on_target", [{"id": i, "gender": "male" if i % 2 else "female"} for i in range(1, 101)],
        [{"gender": {"male": 50.0, "female": 50.0}}], report=False)

    many = {f"v{n}": {code: random.Random(100 + n).randint(5, 40) for code in "abcde"} for n in range(8)}
    even = [{column: {code: 20.0 for code in "abcde"}} for column in many]
    run("many_variables", sample(10, 1000, many), even, cap=5.0)

    run("large", sample(11, 5000, {"gender": GENDER, "age": AGE, "region": REGION}, missing=0.02),
        [GENDER_TARGET, AGE_TARGET, REGION_TARGET], cap=4.0)

    run("error_targets_not_100", sample(12, 100, {"gender": GENDER}),
        [{"gender": {"male": 49.0, "female": 50.0}}], error="invalid_targets")

    run("error_cap_of_1", sample(12, 100, {"gender": GENDER}), [GENDER_TARGET], error="invalid_cap", cap=1.0)

    run("error_all_rows_incomplete",
        [{"id": 1, "gender": "male"}, {"id": 2, "age": "18-34"}],
        [GENDER_TARGET, AGE_TARGET], error="no_complete_rows", cap=4.0)


if __name__ == "__main__":
    main()
