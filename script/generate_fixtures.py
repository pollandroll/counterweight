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


def query(where):
    """The pandas query string for a fixture filter: {column: code or list of codes}."""
    def term(column, value):
        return f"`{column}` in {value!r}" if isinstance(value, list) else f"`{column}` == {value!r}"
    return " and ".join(term(column, value) for column, value in where.items())


def pairs(targets):
    """Targets as lists of pairs: [[column, [[code, share], ...]], ...]."""
    return [[column, [[code, share] for code, share in shares.items()]]
            for target in targets for column, shares in target.items()]


def sharing_empty(targets, rows):
    """`targets` with the share of each category nobody is in handed to the
    other categories of its variable, in proportion to theirs.

    Counterweight does this itself and weightipy does not, so weightipy is
    given these targets where the fixture stores the original ones.
    """
    def shared(column, shares):
        filled = {code: share for code, share in shares.items() if any(row.get(column) == code for row in rows)}
        whole = sum(filled.values())
        return {code: share / whole * 100 for code, share in filled.items()}
    return [{column: shared(column, shares) for column, shares in target.items()} for target in targets]


def plain(value):
    """numpy scalars as Python's, for JSON."""
    return value.item() if isinstance(value, np.generic) else value


def scheme_pairs(scheme):
    """A scheme dict with its mappings as lists of pairs, like `pairs`."""
    def simple(distributions):
        return [[column, [[plain(code), plain(value)] for code, value in shares.items()]]
                for column, shares in distributions.items()]
    if "segment_by" not in scheme:
        return {"distributions": simple(scheme)}
    return {"segment_by": scheme["segment_by"],
            "segment_targets": [[segment, plain(size)] for segment, size in scheme["segment_targets"].items()],
            "segments": [[segment, simple(distributions)] for segment, distributions in scheme["segments"].items()]}


def outcome(scheme, rows, report=True):
    """What weightipy returns for the rows: the weights, and the report if asked."""
    with contextlib.redirect_stdout(io.StringIO()):
        weighted = wp.weight_dataframe(df=pd.DataFrame(rows), scheme=scheme, weight_column="weight")
        summaries = scheme.report() if report else {}
    # A row outside every group has no weight (NaN in weightipy).
    expected = {"weights": [None if pd.isna(w) else float(w) for w in weighted["weight"]]}
    if report:
        expected["report"] = {
            group: {label: float(value) for label, value in entry["summary"].to_dict().items()}
            for group, entry in summaries.items()}
    return expected


def write(case, directory=FIXTURES):
    directory.mkdir(parents=True, exist_ok=True)
    (directory / f"{case['name']}.json").write_text(json.dumps(case, indent=1) + "\n")
    result = "error" if "error" in case["expected"] else "ok"
    print(f"{case['name']}: {len(case['rows'])} rows, {result}")


def run(name, rows, targets=None, groups=None, group_targets=None, report=True, error=None, share_empty=False,
        **rim_params):
    """One group named GROUP with `targets`, or `groups`: [(name, filter, targets), ...].

    `error` names the failure weightipy is expected to end in, if any.
    `share_empty` is for a single group with a category nobody is in: see `sharing_empty`.
    """
    groups = groups or [(GROUP, None, targets)]
    scheme = wp.Rim("scheme", verbose=report, **rim_params)
    case = {
        "name": name,
        "weightipy_version": wp.__version__,
        "rim_params": rim_params,
        "groups": [{"name": group, "filter": where, "targets": pairs(targets)} for group, where, targets in groups],
        "group_targets": group_targets,
        "rows": rows,
    }
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            for group, where, targets in groups:
                scheme.add_group(name=group, filter_def=query(where) if where else None,
                                 targets=sharing_empty(targets, rows) if share_empty else targets)
            if group_targets:
                scheme.group_targets(group_targets)
        case["expected"] = outcome(scheme, rows, report)
        if error:
            raise AssertionError(f"{name}: weightipy was expected to fail ({error})")
    except AssertionError:
        raise
    except Exception as failure:
        if not error:
            raise
        case["expected"] = {"error": error, "message": f"{type(failure).__name__}: {failure}"}
    write(case)


def run_scheme(name, rows, scheme=None, reference=None, **rim_params):
    """A scheme built by weightipy from a scheme dict, or from `reference`.

    reference: {"rows": [...], "args": {...}}, the arguments of scheme_dict_from_df
    or of scheme_dict_from_long_df. The dict weightipy derives is then stored too.
    """
    case = {"name": name, "weightipy_version": wp.__version__, "rim_params": rim_params}
    if reference:
        builder = wp.scheme_dict_from_long_df if "col_variable" in reference["args"] else wp.scheme_dict_from_df
        scheme = builder(pd.DataFrame(reference["rows"]), **reference["args"])
        case["reference"] = reference
    else:
        case["scheme"] = scheme_pairs(scheme)
    case["rows"] = rows
    rim = wp.scheme_from_dict(scheme, name="scheme", rim_params={"verbose": True, **rim_params})
    case["expected"] = outcome(rim, rows)
    if reference:
        case["expected"]["targets"] = scheme_pairs(scheme)
    write(case)


def validate(name, rows, targets):
    """The issues weightipy finds in the rows, for one group named GROUP with `targets`.

    No filtered group: weightipy checks every group against all the rows.
    """
    scheme = wp.Rim("scheme")
    scheme.add_group(name=GROUP, targets=targets)
    found = wp.validate_scheme(pd.DataFrame(rows), scheme, raise_error=False)
    write({
        "name": name,
        "weightipy_version": wp.__version__,
        "groups": [{"name": GROUP, "filter": None, "targets": pairs(targets)}],
        "rows": rows,
        "expected": {"issues": [[issue.group, issue.variable, issue.issue_type, issue.severity]
                                for issue in found.itertuples()]},
    }, FIXTURES / "validation")


GENDER = {"male": 60, "female": 40}
AGE = {"18-34": 50, "35-49": 30, "50+": 20}
REGION = {"north": 10, "south": 40, "east": 25, "west": 25}

GENDER_TARGET = {"gender": {"male": 49.0, "female": 51.0}}
AGE_TARGET = {"age": {"18-34": 30.0, "35-49": 40.0, "50+": 30.0}}
REGION_TARGET = {"region": {"north": 25.0, "south": 25.0, "east": 25.0, "west": 25.0}}

PEOPLE = {"gender": GENDER, "age": AGE, "region": REGION}
OLDER = {"age": {"18-34": 20.0, "35-49": 30.0, "50+": 50.0}}
BY_GENDER = [("men", {"gender": "male"}, [AGE_TARGET, REGION_TARGET]),
             ("women", {"gender": "female"}, [OLDER, REGION_TARGET])]

INTEGER_CODES = {"q1": {1: 70, 2: 30}, "q2": {10: 20, 20: 30, 30: 50}}
INTEGER_TARGETS = [{"q1": {1: 50.0, 2: 50.0}}, {"q2": {10: 33.0, 20: 33.0, 30: 34.0}}]


def main():
    run("two_variables", sample(1, 300, {"gender": GENDER, "age": AGE}),
        [GENDER_TARGET, AGE_TARGET])

    run("three_variables", sample(2, 500, {"gender": GENDER, "age": AGE, "region": REGION}),
        [GENDER_TARGET, AGE_TARGET, REGION_TARGET])

    run("integer_codes", sample(3, 300, INTEGER_CODES), INTEGER_TARGETS)

    # The exact payload shape Sumo receives from poll&roll: string column names,
    # a code with a target but no respondent, default cap of 4. Counterweight
    # shares the target of that code among the others, unlike weightipy.
    run("sumo_readme_example",
        [{"interview_id": 1, "346": 680, "345": 678}, {"interview_id": 2, "346": 681, "345": 679}],
        [{"345": {678: 49.0, 679: 51.0}}, {"346": {680: 30.0, 681: 40.0, 682: 30.0}}],
        cap=4.0, share_empty=True)

    skewed = sample(4, 400, {"gender": {"male": 90, "female": 10}, "age": {"18-34": 80, "35-49": 15, "50+": 5}})
    for name, params in {"skewed_without_cap": {}, "skewed_cap_4": {"cap": 4.0}, "skewed_cap_2": {"cap": 2.0},
                         "skewed_cap_1_2": {"cap": 1.2}, "max_iterations_reached": {"max_iterations": 3}}.items():
        run(name, skewed, [GENDER_TARGET, AGE_TARGET], **params)

    run("missing_answers", sample(5, 300, {"gender": GENDER, "age": AGE}, missing=0.1),
        [GENDER_TARGET, AGE_TARGET], cap=4.0)

    # Missing answers turn an integer column into floats in pandas.
    run("missing_answers_integer_codes", sample(6, 300, INTEGER_CODES, missing=0.1), INTEGER_TARGETS, cap=4.0)

    # Nobody is 50+: Counterweight shares that target among the other ages.
    run("code_without_respondents", sample(7, 300, {"gender": GENDER, "age": {"18-34": 60, "35-49": 40}}),
        [GENDER_TARGET, AGE_TARGET], share_empty=True)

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

    group_cases()
    total_cases()
    scheme_cases()
    validation_cases()


def group_cases():

    run("groups_by_gender", sample(20, 400, PEOPLE), groups=BY_GENDER)

    # Rows with no gender are in no group; rows with no age or region are in
    # their group but not raked.
    run("groups_missing_answers", sample(21, 400, PEOPLE, missing=0.05), groups=BY_GENDER, cap=3.0)

    run("groups_partial_coverage", sample(22, 400, PEOPLE),
        groups=[("north", {"region": "north"}, [GENDER_TARGET, AGE_TARGET]),
                ("south", {"region": "south"}, [GENDER_TARGET, OLDER])])

    run("groups_filter_on_several_codes", sample(23, 400, PEOPLE),
        groups=[("north_south", {"region": ["north", "south"]}, [GENDER_TARGET, AGE_TARGET]),
                ("east_west", {"region": ["east", "west"]}, [GENDER_TARGET, OLDER])])

    run("groups_filter_on_two_columns", sample(24, 800, {**PEOPLE, "panel": {"a": 50, "b": 50}}),
        groups=[("young_men", {"gender": "male", "age": "18-34"}, [REGION_TARGET, {"panel": {"a": 40.0, "b": 60.0}}]),
                ("young_women", {"gender": "female", "age": "18-34"},
                 [REGION_TARGET, {"panel": {"a": 60.0, "b": 40.0}}])])

    numbered = sample(25, 400, {"wave": {1: 50, 2: 50}, **INTEGER_CODES}, missing=0.03)
    run("groups_integer_filter", numbered,
        groups=[("wave_1", {"wave": 1}, INTEGER_TARGETS), ("wave_2", {"wave": 2}, INTEGER_TARGETS)], cap=4.0)

    # The second group takes the rows both groups hold.
    overlapping = [("men", {"gender": "male"}, [AGE_TARGET, REGION_TARGET]),
                   ("north", {"region": "north"}, [GENDER_TARGET, AGE_TARGET])]
    run("groups_overlapping", sample(26, 400, PEOPLE), groups=overlapping)

    run("group_targets", sample(27, 400, PEOPLE), groups=BY_GENDER, group_targets={"men": 49.0, "women": 51.0})
    run("group_targets_as_fractions", sample(27, 400, PEOPLE), groups=BY_GENDER,
        group_targets={"men": 0.3, "women": 0.7})
    run("group_targets_missing_answers", sample(28, 400, PEOPLE, missing=0.05), groups=BY_GENDER,
        group_targets={"men": 49.0, "women": 51.0}, cap=3.0)
    run("group_targets_partial_coverage", sample(22, 400, PEOPLE),
        groups=[("north", {"region": "north"}, [GENDER_TARGET, AGE_TARGET]),
                ("south", {"region": "south"}, [GENDER_TARGET, OLDER])],
        group_targets={"north": 60.0, "south": 40.0})

    run("error_group_without_rows", sample(29, 100, PEOPLE),
        groups=[("men", {"gender": "male"}, [AGE_TARGET, REGION_TARGET]),
                ("other", {"gender": "other"}, [AGE_TARGET, REGION_TARGET])], error="no_complete_rows")
    run("error_group_targets_overlap", sample(26, 400, PEOPLE), groups=overlapping,
        group_targets={"men": 50.0, "north": 50.0}, error="invalid_group_targets")
    run("error_group_targets_missing_group", sample(20, 400, PEOPLE), groups=BY_GENDER,
        group_targets={"men": 100.0}, error="invalid_group_targets")


def total_cases():
    run("total", sample(30, 300, {"gender": GENDER, "age": AGE}), [GENDER_TARGET, AGE_TARGET], total=1000)
    run("total_with_cap", sample(4, 400, {"gender": {"male": 90, "female": 10}, "age": AGE}),
        [GENDER_TARGET, AGE_TARGET], cap=2.0, total=250.5)

    # The rows that are not raked keep a weight of 1.
    run("total_missing_answers", sample(31, 300, {"gender": GENDER, "age": AGE}, missing=0.1),
        [GENDER_TARGET, AGE_TARGET], total=1000)

    run("total_groups", sample(32, 400, PEOPLE), groups=BY_GENDER, total=2000)
    run("total_group_targets", sample(32, 400, PEOPLE), groups=BY_GENDER,
        group_targets={"men": 49.0, "women": 51.0}, total=2000)
    run("total_group_targets_missing_answers", sample(33, 400, PEOPLE, missing=0.05), groups=BY_GENDER,
        group_targets={"men": 49.0, "women": 51.0}, cap=3.0, total=2000)


def reference_sample(seed, size, variables, missing=0.0):
    """Reference rows that each count for `n` people; a few have no count."""
    rng = random.Random(seed)
    rows = sample(seed, size, variables, missing)
    for row in rows:
        if rng.random() >= missing / 2:
            row["n"] = round(rng.uniform(0.2, 3), 3)
    return rows


def scheme_cases():
    survey = sample(40, 400, PEOPLE)
    counts = {"gender": {"male": 4821, "female": 5179}, "age": {"18-34": 3, "35-49": 4, "50+": 3}}
    fractions = {"gender": {"male": 0.481, "female": 0.519}, "age": {"18-34": 0.293, "35-49": 0.377, "50+": 0.33}}

    run_scheme("scheme_from_counts", survey, counts, cap=4.0)
    run_scheme("scheme_from_fractions", survey, fractions)
    run_scheme("scheme_with_total", survey, counts, total=1500)

    # Whole numbers mixed with floats.
    mixed = {"gender": {"male": 4821, "female": 5179.37, "other": 12.81}, "age": {"18-34": 2, "35-49": 3.5, "50+": 3}}
    run_scheme("scheme_from_whole_numbers_and_floats", survey, mixed)

    regions = {"segment_by": "region",
               "segment_targets": {"north": 1210, "south": 3405.5, "east": 2790, "west": 2594.5},
               "segments": {"north": counts, "south": fractions, "east": counts,
                            "west": {"gender": {"male": 1, "female": 1}}}}
    run_scheme("scheme_segmented", survey, regions)
    run_scheme("scheme_segmented_with_total", survey, regions, cap=3.0, total=10000)

    # A segment named "1" holds the rows coded 1, and those coded "1".
    waves = sample(41, 400, {"wave": {1: 40, 2: 30, "3": 30}, **INTEGER_CODES})
    by_question = {"q1": {1: 1, 2: 1}, "q2": {10: 33, 20: 33, 30: 34}}
    run_scheme("scheme_segmented_numeric_names", waves,
               {"segment_by": "wave", "segment_targets": {"1": 2, "2": 1, "3": 1},
                "segments": {"1": by_question, "2": by_question, "3": by_question}})

    census = reference_sample(42, 3000, PEOPLE, missing=0.04)
    run_scheme("scheme_from_reference_rows", survey,
               reference={"rows": census, "args": {"cols_weighting": ["gender", "age"], "col_freq": "n"}}, cap=4.0)
    run_scheme("scheme_from_reference_rows_segmented", survey,
               reference={"rows": census,
                          "args": {"cols_weighting": ["gender", "age"], "col_freq": "n", "col_filter": "region"}})

    # Whole counts and integer codes.
    panel = [{**row, "n": 1 + row["id"] % 3} for row in sample(43, 1000, {"wave": {1: 60, 2: 40}, **INTEGER_CODES})]
    numbered = sample(44, 400, {"wave": {1: 50, 2: 50}, **INTEGER_CODES})
    run_scheme("scheme_from_reference_counts", numbered,
               reference={"rows": panel, "args": {"cols_weighting": ["q1", "q2"], "col_freq": "n"}})
    run_scheme("scheme_from_reference_counts_segmented", numbered,
               reference={"rows": panel,
                          "args": {"cols_weighting": ["q1", "q2"], "col_freq": "n", "col_filter": "wave"}})

    def table(region, seed):
        rng = random.Random(seed)
        return [{"region": region, "variable": variable, "category": code, "value": round(rng.uniform(100, 900), 2)}
                for variable, codes in {"age": AGE, "gender": GENDER}.items() for code in codes]

    long_args = {"col_variable": "variable", "col_category": "category", "col_value": "value"}
    run_scheme("scheme_from_long_table", survey, reference={"rows": table("all", 45), "args": long_args})
    run_scheme("scheme_from_long_table_segmented", survey,
               reference={"rows": [row for seed, region in enumerate(["west", "north", "east", "south"])
                                   for row in table(region, 46 + seed)],
                          "args": {**long_args, "col_filter": "region"}})


def validation_cases():
    both = [GENDER_TARGET, AGE_TARGET]
    validate("clean", sample(50, 300, {"gender": GENDER, "age": AGE}), both)
    validate("missing_answers", sample(51, 300, {"gender": GENDER, "age": AGE}, missing=0.1), both)
    validate("code_without_target", sample(53, 300, {"gender": {"male": 55, "female": 40, "other": 5}, "age": AGE}),
             both)

    # A category with a target of 0 may have no respondent.
    nobody_over_50 = sample(52, 300, {"gender": GENDER, "age": {"18-34": 60, "35-49": 40}})
    validate("code_without_respondents", nobody_over_50, both)
    validate("zero_target_without_respondents", nobody_over_50,
             [GENDER_TARGET, {"age": {"18-34": 45.0, "35-49": 55.0, "50+": 0.0}}])

    validate("missing_column", sample(54, 100, {"gender": GENDER}), [GENDER_TARGET, REGION_TARGET])
    validate("several_issues",
             sample(56, 300, {"gender": GENDER, "age": AGE, "region": {"north": 50, "south": 45, "centre": 5}},
                    missing=0.05),
             [GENDER_TARGET, OLDER, REGION_TARGET])


if __name__ == "__main__":
    main()
