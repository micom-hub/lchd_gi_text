# From the lchd_gi_text project root:
# source("MICOM_GI_Review_Demo.R")
# demo <- run_micom_gi_review_demo()             # simulated output, no Ollama
# demo <- run_micom_gi_review_demo(live = TRUE)  # fresh local Ollama run

#setwd("C:/Users/alvarojh/Documents/GitHub/lchd_gi_text")
#source(file.choose())


run_micom_gi_review_demo <- function(live = FALSE, model = "phi4-mini:3.8b") {
  helper <- "R/extraction/mdss_review_export.R"
  if (!file.exists(helper)) {
    stop("Run from the lchd_gi_text project root with the review helper installed.")
  }
  if (live) {
    source("R/load_project.R")
  }
  source(helper)

  if (live) {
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

  record_review <- workflow_output[["diagnostics"]]
  expected_columns <- c("record_id", "status", "review_required", "review_reason")
  if (!all(expected_columns %in% names(record_review))) {
    stop(
      "The workflow diagnostics are missing review columns. ",
      "Check the diagnostics block in reconciliation_tidy.R."
    )
  }
  record_review <- record_review[, expected_columns]
  names(record_review) <- c(
    "record_id", "record_status", "record_review_required", "record_review_reason"
  )

  food_review <- mdss_review_food_rows(workflow_output[["foods"]])
  food_review <- dplyr::left_join(food_review, record_review, by = "record_id")

  prepared <- workflow_output[["prepared_records"]]
  source_visits <- purrr::map2_dfr(
    prepared[["record_id"]],
    prepared[["audit_record"]],
    function(id, audit) {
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
  stopifnot(identical(sort(source_visits$source_index), c(0L, 1L)))
  visit_review <- dplyr::left_join(source_visits, record_review, by = "record_id")

  if (!live) {
    stopifnot(
      nrow(visit_review) == 2L,
      all(visit_review$record_review_required),
      is.na(visit_review$visit_date[visit_review$source_index == 1L]),
      all(food_review$record_review_required),
      all(!food_review$review_required)
    )
  }

  cat("\nRecord review\n")
  print(record_review, width = Inf)
  cat("\nFood review\n")
  print(food_review[, c(
    "food_text", "food_standardized", "respondent_relationship",
    "review_required", "review_reason", "record_review_required"
  )], width = Inf)
  cat("\nOriginal visits and record review status\n")
  print(visit_review, width = Inf)

  invisible(list(
    workflow_output = workflow_output,
    record_review = record_review,
    food_review = food_review,
    visit_review = visit_review
  ))
}

test_food <- data.frame(food = "bagel", relationship = "unclear")
flagged_food <- mdss_review_food_rows(test_food)
print(flagged_food[, c("food_text", "review_required", "review_reason")])
