# YU ZHAO 30/11/2026
# Generate reproducible cohort from MIMIC-ED database

# =====================================================================
# Objective: Use the ICD-10 head injury code list—generated via the '01' script—to query the MIMIC-IV-ED dataset, resulting in a cohort where each row corresponds to a single ED stay.
# input：diagnosis.csv.gz, edstays.csv.gz, triage.csv.gz: https://physionet.org/content/mimic-iv-ed/2.2/
# output ed_cohort_all.rds, head_injury_cohort.csv,
#       cohort_flow.csv, unmatched_head_codes.csv
# =====================================================================

# ---- 0. load package ------------------------------------------------
rm(list = ls())
library(readr)   
library(dplyr)  

mimic_dir    <- "P:/PhD thesis/Postdoc/NYU/MIMIC_ED_Head_Injury_Demo/MIMIC_ED_Head_Injury_Demo/mimic_db"      
codelist_dir <- "P:/PhD thesis/Postdoc/NYU/MIMIC_ED_Head_Injury_Demo/MIMIC_ED_Head_Injury_Demo/codelists"             # path to head_injury_codelist_initial.csv and head_injury_codelist_all_phases.csv
output_dir   <- "P:/PhD thesis/Postdoc/NYU/MIMIC_ED_Head_Injury_Demo/MIMIC_ED_Head_Injury_Demo/ed_cohort_output"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

# ---- 2. load data  ----------------------------------------------------
read_mimic <- function(file, keep) {
  read_csv(
    file.path(mimic_dir, file),
    col_select = all_of(keep),
    col_types  = cols(.default = col_character()),
    na         = c("", "NA"),
    progress   = FALSE
  )
}

diagnosis <- read_mimic("diagnosis.csv.gz",
                        c("subject_id", "stay_id", "seq_num", "icd_code", "icd_version"))
edstays   <- read_mimic("edstays.csv.gz",
                        c("subject_id", "stay_id", "hadm_id", "intime", "outtime"))
triage    <- read_mimic("triage.csv.gz",
                        c("stay_id", "acuity"))

# load codelist
initial_codes <- read_csv(file.path(codelist_dir, "head_injury_codelist_initial.csv"),
                          col_types = cols(.default = col_character()))
all_codes     <- read_csv(file.path(codelist_dir, "head_injury_codelist_all_phases.csv"),
                          col_types = cols(.default = col_character()))

# ---- 3. Basic check: edstays and triage must follow a "one stay per line" format ---------------
edstays <- distinct(edstays)
triage  <- distinct(triage)
stopifnot(
  "duplicate stay_id in edstays" = !anyDuplicated(edstays$stay_id),
  "duplicate stay_id in triage"  = !anyDuplicated(triage$stay_id)
)

# ---- 4. diagnosis one to many：multiple clinical encounters within a single hospital stay-----
diagnosis <- diagnosis %>%
  distinct() %>%
  mutate(
    # Ensure consistency with the encoding table format
    icd_norm    = toupper(gsub("[[:space:].]", "", icd_code)),
    icd_version = suppressWarnings(as.integer(icd_version)),
    seq_num     = suppressWarnings(as.integer(seq_num)),
    
    is10  = icd_version %in% 10L & !is.na(icd_norm) & icd_norm != "",
    is9   = icd_version %in% 9L  & !is.na(icd_norm) & icd_norm != "",
    first10 = is10 & seq_num %in% 1L,# Primary diagnosis                       
    
    hit        = is10 & icd_norm %in% initial_codes$icd_code,  # Matches the "initial"
    known_head = is10 & icd_norm %in% all_codes$icd_code,      # Matches the "all_phase"
    # Conditions resembling head injuries (S00–S09) but not included in the coding table: do not classify as negative; record separately.
    unknown_head = is10 & grepl("^S0[0-9]", icd_norm) & !known_head
  )

# ---- 5. One ED stay per line -------------------------------------
visits <- diagnosis %>%
  group_by(stay_id) %>%
  summarise(
    n_diagnosis_rows          = n(),
    n_icd10_rows              = sum(is10),
    n_icd9_rows               = sum(is9),
    n_first_icd10_rows        = sum(first10),
    n_head_initial_rows       = sum(hit),
    n_head_initial_first_rows = sum(hit & first10),
    n_unknown_head_rows       = sum(unknown_head),
    n_unknown_head_first_rows = sum(unknown_head & first10),
    .groups = "drop"
  )

# ---- 6. combine to edstays ------------------
cohort <- edstays %>%
  left_join(visits, by = "stay_id") %>%
  mutate(across(starts_with("n_"), ~ coalesce(.x, 0L))) %>%
  left_join(triage, by = "stay_id")

# 防止 join 之后行数变化
stopifnot("join altered the number of ED stays" = nrow(cohort) == nrow(edstays))

# ---- 7. Defining Head Injury Cases ---------------------------------------------
# head_any   : An initial head injury code appears in any diagnosis position
# head_first : An initial head injury code appears only in the first diagnosis position
# Cases with no ICD-10 diagnosis (i.e., ICD-9 or no diagnosis) or with "unresolved" head-related codes are assigned NA, rather than FALSE
cohort <- cohort %>%
  mutate(
    has_icd10       = n_icd10_rows > 0,
    has_first_icd10 = n_first_icd10_rows > 0,
    
    head_any = case_when(
      !has_icd10                                      ~ NA,
      n_head_initial_rows == 0 & n_unknown_head_rows > 0 ~ NA,
      TRUE                                            ~ n_head_initial_rows > 0
    ),
    head_first = case_when(
      !has_first_icd10                                          ~ NA,
      n_head_initial_first_rows == 0 & n_unknown_head_first_rows > 0 ~ NA,
      TRUE                                                      ~ n_head_initial_first_rows > 0
    )
  )

# ---- 8. triage and ED length of stay ----------------------------------------
cohort <- cohort %>%
  mutate(
    acuity_num = suppressWarnings(as.numeric(acuity)),
    acuity     = if_else(acuity_num %in% 1:5, acuity_num, NA_real_),  # 1-5
    
    intime_dt  = as.POSIXct(intime,  format = "%Y-%m-%d %H:%M:%S", tz = "UTC"),
    outtime_dt = as.POSIXct(outtime, format = "%Y-%m-%d %H:%M:%S", tz = "UTC"),
    ed_los_hours = as.numeric(difftime(outtime_dt, intime_dt, units = "hours")),
    ed_los_hours = if_else(!is.na(ed_los_hours) & ed_los_hours >= 0, ed_los_hours, NA_real_),
    
    linked_hospital_admission = !is.na(hadm_id)   
  ) %>%
  dplyr::select(-acuity_num, -intime_dt, -outtime_dt)

# ---- 9. Queue Workflow Table + Unmatched Codes ---------------------------------------
cohort_flow <- tibble(
  stage = c("all_ed_stays",
            "with_any_diagnosis_row",
            "with_icd10_diagnosis",
            "head_any_status_resolved",
            "head_any_cases",
            "head_first_cases"),
  n_stays = c(nrow(cohort),
              sum(cohort$n_diagnosis_rows > 0),
              sum(cohort$has_icd10),
              sum(!is.na(cohort$head_any)),
              sum(cohort$head_any   %in% TRUE),
              sum(cohort$head_first %in% TRUE))
)

# For codes that resemble the S00–S09 pattern but are not included in your coding scheme, we should check it
unmatched_head_codes <- diagnosis %>%
  filter(unknown_head) %>%
  count(icd_norm, icd_version, name = "n_diagnosis_rows", sort = TRUE)

print(cohort_flow)
message("Unmatched head-like codes: ", nrow(unmatched_head_codes))

# ---- 10. Save --------------------------------------------------------
# Including the patient data (I did not include in the GitHub)
saveRDS(cohort, file.path(output_dir, "ed_cohort_all.rds"))
write_csv(filter(cohort, head_any %in% TRUE),
          file.path(output_dir, "head_injury_cohort.csv"), na = "")

write_csv(cohort_flow,           file.path(output_dir, "cohort_flow.csv"))
write_csv(unmatched_head_codes,  file.path(output_dir, "unmatched_head_codes.csv"))