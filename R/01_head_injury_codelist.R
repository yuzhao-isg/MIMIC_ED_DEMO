# YU ZHAO 30/11/2026
# Scope: complete, valid S00-S09 codes in FY2016-FY2020.

# Initial/active treatment is a coding phase, not a first-ever injury.
# This is a project-specific head-injury codelist, not a validated TBI phenotype


build_head_injury_codelist <- function(
    output_dir = "~",# getwd() 
    codelist_dir = file.path(output_dir, "codelists"),
    download_missing = TRUE) {
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(codelist_dir, recursive = TRUE, showWarnings = FALSE)
  
  # 1. Pin the public sources and their downloaded-byte checksums.
  # FY2016 is an ORDER file with a valid-code/header flag.
  # FY2017-FY2020 are CODES files containing valid codes only.
  sources <- data.frame(
    fiscal_year = 2016:2020,
    filename = c(
      "ICD10CM_FY2016_code_descriptions.zip",
      "icd10cm_codes_2017.txt",
      "2018-ICD-10-CM-Codes-File.zip",
      "icd10cm_codes_2019.txt",
      "icd10cm_codes_2020.txt"
    ),
    archive_member = c(
      "icd10cm_order_2016.txt", "", "icd10cm_codes_2018.txt", "", ""
    ),
    file_format = c("order", "codes", "codes", "codes", "codes"),
    expected_md5 = c(
      "1783bcf1d981b0ed4812dd3f18383c37",
      "a9654af802b9b329da5395978ffa981f",
      "05f5e96d436cdbc87392ef4c6aa7cb2c",
      "003f9dd0ecf04c79f92f94fc74064218",
      "763d51bb0317eb75a69418393112bd9f"
    ),
    stringsAsFactors = FALSE
  )
  base_url <- paste0(
    "https://ftp.cdc.gov/pub/Health_Statistics/NCHS/",
    "Publications/ICD10CM/"
  )
  sources$source_url <- paste0(
    base_url, sources$fiscal_year, "/", sources$filename
  )
  sources$valid_from <- paste0(sources$fiscal_year - 1L, "-10-01")
  sources$valid_to <- paste0(sources$fiscal_year, "-09-30")
  
  read_source <- function(i) {
    s <- sources[i, , drop = FALSE]
    archive_path <- file.path(codelist_dir, s$filename)
    if (!file.exists(archive_path)) {
      if (!download_missing) {
        stop("Missing public source: ", archive_path)
      }
      message("Downloading FY", s$fiscal_year, " public code file...")
      partial_path <- paste0(archive_path, ".part")
      status <- utils::download.file(
        s$source_url, destfile = partial_path, mode = "wb", quiet = FALSE
      )
      if (!identical(status, 0L) && !identical(status, 0)) {
        stop("Download failed: ", s$source_url)
      }
      if (!file.rename(partial_path, archive_path)) {
        stop("Could not save downloaded source: ", archive_path)
      }
    }
    
    checksum <- unname(tools::md5sum(archive_path))
    if (is.na(checksum) || checksum != s$expected_md5) {
      stop(
        "Source checksum differs for FY", s$fiscal_year,
        ". Check the source before updating the pinned checksum: ",
        s$source_url
      )
    }
    
    text_path <- archive_path
    if (nzchar(s$archive_member)) {
      members <- utils::unzip(archive_path, list = TRUE)$Name
      if (!s$archive_member %in% members) {
        stop("Expected text member is absent: ", s$archive_member)
      }
      extract_dir <- tempfile(paste0("icd_fy", s$fiscal_year, "_"))
      dir.create(extract_dir)
      on.exit(unlink(extract_dir, recursive = TRUE), add = TRUE)
      utils::unzip(
        archive_path, files = s$archive_member, exdir = extract_dir
      )
      text_path <- file.path(extract_dir, s$archive_member)
    }
    
    lines <- readLines(text_path, encoding = "UTF-8", warn = FALSE)
    lines <- sub("^\ufeff", "", lines)
    lines <- lines[nzchar(trimws(lines))]
    category_names <- NULL
    
    if (s$file_format == "order") {
      # Official ORDER layout: code 7:13; valid flag 15; long title 78:end.
      flag <- substr(lines, 15L, 15L)
      if (any(!flag %in% c("0", "1"))) {
        stop("Unexpected valid-code flag in ORDER file.")
      }
      all_codes <- trimws(substr(lines, 7L, 13L))
      all_titles <- trimws(substring(lines, 78L))
      cat_rows <- grepl("^S0[0-9]$", all_codes) & flag == "0"
      category_names <- setNames(all_titles[cat_rows], all_codes[cat_rows])
      valid <- flag == "1"
      codes <- all_codes[valid]
      descriptions <- all_titles[valid]
    } else {
      # Official CODES layout: code 1:7; blank 8; long title 9:end.
      codes <- trimws(substr(lines, 1L, 7L))
      descriptions <- trimws(substring(lines, 9L))
    }
    
    if (anyDuplicated(codes) ||
        any(!grepl("^[A-Z][0-9][A-Z0-9]{1,5}$", codes)) ||
        any(!nzchar(descriptions))) {
      stop("Code-file validation failed for FY", s$fiscal_year)
    }
    
    keep <- grepl("^S0[0-9]", codes)
    head <- data.frame(
      icd_code = codes[keep],
      icd_version = 10L,
      description_en = descriptions[keep],
      fiscal_year = s$fiscal_year,
      valid_from = s$valid_from,
      valid_to = s$valid_to,
      stringsAsFactors = FALSE
    )
    if (!nrow(head) || any(nchar(head$icd_code) != 7L)) {
      stop("Expected complete seven-character head-injury codes.")
    }
    head$category <- substr(head$icd_code, 1L, 3L)
    head$encounter_char <- substr(head$icd_code, 7L, 7L)
    head$encounter_phase <- "unclassified"
    head$encounter_phase[
      head$encounter_char %in% c("A", "B", "C")
    ] <- "initial"
    head$encounter_phase[
      head$encounter_char %in% c(
        "D", "E", "F", "G", "H", "J", "K", "M", "N", "P", "Q", "R"
      )
    ] <- "subsequent"
    head$encounter_phase[head$encounter_char == "S"] <- "sequela"
    if (any(head$encounter_phase == "unclassified")) {
      stop("An encounter character requires manual review.")
    }
    head$include_demo <- head$encounter_phase == "initial"
    
    # Independent semantic check against the official full description.
    initial_in_title <- grepl(
      "initial encounter", head$description_en, ignore.case = TRUE
    )
    if (any(head$include_demo != initial_in_title)) {
      stop("Encounter character and official description disagree.")
    }
  }
  
  # 2. Read all years; keep code-year history separately from the join table.
  parsed <- lapply(seq_len(nrow(sources)), read_source)
  sources$actual_md5 <- vapply(parsed, function(x) x$md5, character(1))
  annual <- do.call(rbind, lapply(parsed, function(x) x$head))
  annual <- annual[order(annual$icd_code, annual$fiscal_year), ]
  rownames(annual) <- NULL
  by_year <- do.call(rbind, lapply(parsed, function(x) x$summary))
  
  # 3. Collapse years to ONE ROW PER CODE to avoid multiplying MIMIC rows.
  pieces <- split(annual, annual$icd_code)
  codelist <- do.call(rbind, lapply(pieces, function(x) {
    latest <- x[which.max(x$fiscal_year), , drop = FALSE]
    code <- latest$icd_code
    category <- latest$category
    data.frame(
      icd_code = code,
      icd_version = 10L,
      description_en = latest$description_en,
      encounter_phase = latest$encounter_phase,
      include_demo = latest$include_demo,
      reason = if (latest$include_demo) {
        "Included: valid S00-S09 code for initial/active treatment"
      } else if (latest$encounter_phase == "subsequent") {
        "Excluded: subsequent-treatment encounter"
      } else {
        "Excluded: sequela of a previous injury"
      },
      first_fiscal_year = min(x$fiscal_year),
      last_fiscal_year = max(x$fiscal_year),
      source_fiscal_years = paste(sort(unique(x$fiscal_year)), collapse = ";"),
      description_fiscal_year = latest$fiscal_year,
      description_changed = length(unique(x$description_en)) > 1L,
      stringsAsFactors = FALSE
    )
  }))
  rownames(codelist) <- NULL
  codelist <- codelist[order(codelist$icd_code), ]
  initial <- codelist[codelist$include_demo, , drop = FALSE]
  
  # 4. Validate the matching key and several known positive/negative examples.
  stopifnot(
    !anyDuplicated(codelist[c("icd_code", "icd_version")]),
    !anyDuplicated(annual[c("icd_code", "fiscal_year")]),
    all(codelist$icd_version == 10L),
    all(grepl("^S0[0-9][A-Z0-9]{4}$", codelist$icd_code)),
    all(initial$encounter_phase == "initial"),
    "S060X0A" %in% initial$icd_code,
    !"S060X0D" %in% initial$icd_code,
    !"S060X0S" %in% initial$icd_code,
    all(c("S060X0D", "S060X0S") %in% codelist$icd_code),
    !"S06" %in% codelist$icd_code
  )
  
  # 5. Export UTF-8 CSVs. No patient-level data are created by this script.
  write_csv <- function(x, filename) {
    utils::write.csv(
      x, file.path(output_dir, filename), row.names = FALSE,
      na = "", fileEncoding = "UTF-8"
    )
  }
  write_csv(initial, "head_injury_codelist_initial.csv")
  write_csv(codelist, "head_injury_codelist_all_phases.csv")
}
