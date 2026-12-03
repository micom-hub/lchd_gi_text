# MDSS food standardization and manual review

Place `mdss_review_export.R` in `R/extraction/`. Source it in the demo script and call the food helper on the table you currently pass to `write.csv()`.

```r
source("R/extraction/mdss_review_export.R")
food_export <- mdss_review_food_rows(food_rows)
write.csv(food_export, "mdss_demo_output_review.csv", row.names = FALSE, na = "")
```

Build the visit table before flattening the extraction results. Give it the record ID and source index used in your workflow, the original answer, and an `extraction_status` for each visit. Use `success` for a successful extraction with foods, `no_foods` for a successful empty extraction, and `extraction_failed` when the model call or validation fails. Pass that table to `mdss_review_visit_rows()` and write the result to your visit-level CSV. The failed visit remains visible even if the food table has zero rows for it.

## Draft labeling rule

Keep the full extracted phrase in `food_text`. Group an explicitly mapped preparation under its parent dish in `food_standardized`. Keep the model's `explicit_components` if available. A blank component field means the export did not supply component data. Each independently listed item gets its own row. A named dish such as macaroni and cheese stays together. Unmapped names are normalized for case and whitespace.

The alias table starts with four examples for discussion with the PI. The food flag marks relationships labeled `unclear`. It relies on the relationship returned by extraction. The visit flag identifies failed requests. A successful empty response is recorded as `no_foods`. Neither flag adjudicates correctness.

## Example exports

- `mdss_demo_output_review.csv` extends the existing five-row synthetic demo export.
- `followup_review_examples.csv` shows expected food rows for draft synthetic cases, including attached ingredients and unclear relationships. These are manually annotated examples, with components written using `|` as a delimiter.
- `visit_review_examples.csv` shows a successful visit, an empty result, and a simulated extraction failure.

The historical follow-up labels and scores remain available as the baseline. The examples do not represent a new model run.
