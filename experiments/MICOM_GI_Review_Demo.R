# Demonstrate the review workflow on one fictional MDSS record.
# live = FALSE uses a fixed example of a validation failure.
# live = TRUE runs the current project workflow through local Ollama.
# The model argument is only used for the live run.
run_micom_gi_review_demo <- function(live = FALSE, model = "phi4-mini:3.8b") {
  # These paths are relative to the lchd_gi_text project root.
  helper <- "R/extraction/mdss_review_export.R"
  if (!file.exists(helper)) {
    stop("Run from the lchd_gi_text project root with the review helper installed.")
  }

  # The live branch needs the full MDSS processing workflow.
  # Both branches use the same food standardization and review helper.
  if (live) {
    source("R/load_project.R")
  }
  source(helper)

  if (live) {
    # The bracketed IDs link fields that belong to the same visit.
    # Visit [1] has a restaurant and food answer but no reported date.
    synthetic_mdss <- data.frame(
      record_id = "demo_001",
      Name000 = "[0]Restaurant A[1]Restaurant B",
      Date000 = "[0]06/10/2026",
      Location_Event = "[0]Brighton[1]Howell",
      Food_Consumed = paste0(
        "[0]Burger, onion rings and iced tea",
        "[1]I ate a pretzel. My father ate a hot dog."
      )
    )

    # Run parsing, reconciliation, and validation on the synthetic record.
    # strict_columns = FALSE lets this small example omit other MDSS fields.
    message("Live local Ollama run on one synthetic record.")
    workflow_output <- process_mdss_exposures(
      data = synthetic_mdss,
      id = record_id,
      model = model,
      strict_columns = FALSE,
      progress = FALSE
    )
  } else {
    message("Simulated validation failure. No model call was made.")

    # Store both original visits in the same nested structure used by
    # the workflow's prepared records.
    events <- list(
      list(
        source_group = "restaurant_or_other_event", source_index = 0L,
        source_name = "Restaurant A", date_text = "06/10/2026",
        food_text = "Burger, onion rings and iced tea"
      ),
      list(
        source_group = "restaurant_or_other_event", source_index = 1L,
        source_name = "Restaurant B",
        food_text = "I ate a pretzel. My father ate a hot dog."
      )
    )

    # Simulate a failed validation that still returned some food rows.
    # The source visits, validation result, and extracted foods are all
    # available for the review code below.
    workflow_output <- list(
      prepared_records = tibble::tibble(
        record_id = "demo_001",
        audit_record = list(list(known_exposures = list(explicit_events = events)))
      ),
      diagnostics = tibble::tibble(
        record_id = "demo_001", status = "validation_error",
        review_required = TRUE, review_reason = "validation_failed"
      ),
      foods = tibble::tibble(
        record_id = "demo_001",
        food_text = c("burger", "pretzel"),
        respondent_relationship = "consumed"
      )
    )
  }

  # Read the final status and review reason for each record.
  # Check that the diagnostics include the review columns before using them.
  record_review <- workflow_output[["diagnostics"]]
  expected_columns <- c("record_id", "status", "review_required", "review_reason")
  if (!all(expected_columns %in% names(record_review))) {
    stop(
      "The workflow diagnostics are missing review columns. ",
      "Check the diagnostics block in reconciliation_tidy.R."
    )
  }

  # Give the record-level columns distinct names so they stay separate
  # from the food-level review flag and reason after the join.
  record_review <- record_review[, expected_columns]
  names(record_review) <- c(
    "record_id", "record_status", "record_review_required", "record_review_reason"
  )

  # Standardize the extracted food names and flag unclear relationships.
  # Join by record_id so every extracted food also carries its record status.
  food_review <- mdss_review_food_rows(workflow_output[["foods"]])
  food_review <- dplyr::left_join(food_review, record_review, by = "record_id")

  # Read the visits from the prepared input, where they remain available
  # even if the model returns an incomplete food list or no food rows.
  prepared <- workflow_output[["prepared_records"]]
  source_visits <- purrr::map2_dfr(
    prepared[["record_id"]],
    prepared[["audit_record"]],
    function(id, audit) {
      # Pair each record ID with its audit data, then make one row per visit.
      events <- audit[["known_exposures"]][["explicit_events"]]
      purrr::map_dfr(events, function(event) {
        tibble::tibble(
          record_id = id,
          source_group = event[["source_group"]],
          source_index = event[["source_index"]],
          restaurant = if (is.null(event[["source_name"]])) NA_character_ else event[["source_name"]],
          visit_date = if (is.null(event[["date_text"]])) NA_character_ else event[["date_text"]],
          original_answer = event[["food_text"]]
        )
      })
    }
  )

  # Confirm both expected source visits survived. The joined flag describes
  # the whole record, so it appears on each visit that belongs to that record.
  stopifnot(identical(sort(source_visits$source_index), c(0L, 1L)))
  visit_review <- dplyr::left_join(source_visits, record_review, by = "record_id")

  # The offline example has known results. Check that it preserves both
  # visits and the missing date, and that only the record flag turns on
  # for the returned foods because both are labeled consumed.
  if (!live) {
    stopifnot(
      nrow(visit_review) == 2L,
      all(visit_review$record_review_required),
      is.na(visit_review$visit_date[visit_review$source_index == 1L]),
      all(food_review$record_review_required),
      all(!food_review$review_required)
    )
  }

  # Print the three tables for the demo.
  cat("\nRecord review\n")
  print(record_review, width = Inf)
  cat("\nFood review\n")
  print(food_review[, c(
    "food_text", "food_standardized", "respondent_relationship",
    "review_required", "review_reason", "record_review_required"
  )], width = Inf)
  cat("\nOriginal visits and record review status\n")
  print(visit_review, width = Inf)

  # Return the tables without printing the full list again.
  # Assign the result to demo to use demo$visit_review or save it as a CSV.
  invisible(list(
    workflow_output = workflow_output,
    record_review = record_review,
    food_review = food_review,
    visit_review = visit_review
  ))
}

# Run this separate check after the demo has loaded the review helper.
# Manually label the relationship unclear to check that the food-level flag
# turns on and gives unclear_relationship as the reason.
test_food <- data.frame(food = "bagel", relationship = "unclear")
flagged_food <- mdss_review_food_rows(test_food)
print(flagged_food[, c("food_text", "review_required", "review_reason")])