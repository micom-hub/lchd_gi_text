# Add review columns after extraction and before writing the food-level CSV.
# The alias table is a draft for PI review. Unmapped foods retain their full
# name after case and whitespace normalization.
mdss_review_food_rows <- function(rows) {
  food_column <- if ("food_text" %in% names(rows)) "food_text" else "food"
  relationship_column <- if ("respondent_relationship" %in% names(rows)) {
    "respondent_relationship"
  } else {
    "relationship"
  }
  if (!all(c(food_column, relationship_column) %in% names(rows))) {
    stop("Expected food_text and respondent_relationship, or food and relationship.")
  }

  rows$food_text <- as.character(rows[[food_column]])
  rows$respondent_relationship <- as.character(rows[[relationship_column]])
  normalized <- tolower(trimws(gsub("[[:space:]]+", " ", rows$food_text)))
  aliases <- c(
    "bagel with cream cheese" = "bagel",
    "burrito with black beans, corn and salsa" = "burrito",
    "taco with cabbage" = "taco",
    "salad with cucumber and feta" = "salad"
  )
  mapped <- unname(aliases[normalized])
  rows$food_standardized <- normalized
  rows$food_standardized[!is.na(mapped)] <- mapped[!is.na(mapped)]

  if (!"explicit_components" %in% names(rows)) {
    rows$explicit_components <- rep(NA_character_, nrow(rows))
  }
  rows$review_required <- rows$respondent_relationship %in% "unclear"
  rows$review_reason <- rep(NA_character_, nrow(rows))
  rows$review_reason[rows$review_required] <- "unclear_relationship"
  rows
}

# Accept one row per visit, captured before flattening the food output.
# Use extraction_failed when the call or validation failed, no_foods when a
# successful call returned zero foods, and success when it returned foods.
mdss_review_visit_rows <- function(visits) {
  required <- c("original_answer", "extraction_status")
  if (!all(required %in% names(visits))) {
    stop("Expected original_answer and extraction_status.")
  }
  if (!all(visits$extraction_status %in% c("success", "no_foods", "extraction_failed"))) {
    stop("Unrecognized extraction_status.")
  }

  visits$review_required <- visits$extraction_status == "extraction_failed"
  visits$review_reason <- rep(NA_character_, nrow(visits))
  visits$review_reason[visits$review_required] <- "extraction_failed"
  visits
}
