# Head-injury cohort construction and diagnosis-position comparison in MIMIC-IV-ED

This R project implements a reproducible workflow for identifying head-injury-related emergency department (ED) visits from ICD-10-CM diagnoses, linking diagnosis records to ED stays and triage information, and examining how a first-listed versus any-position diagnosis definition changes case ascertainment.

**Status:** the pipeline is implemented and tested with entirely synthetic records. The public examples below are **not MIMIC results**. Applying it to the full credentialed MIMIC-IV-ED files is a local step; no real-data findings are claimed in this version.

## Question and purpose

Among ED stays with enough ICD-10-CM information to evaluate both definitions, how many initial-treatment head-injury visits are identified at any diagnosis position versus only at the first-listed position? How do the additional visits differ descriptively in triage acuity, linked hospitalization and ED length of stay?

Diagnosis-based exposure definitions determine who enters an EHR cohort. This small project makes that decision explicit and auditable. It demonstrates relational data handling, public-source codelist development, encounter-level phenotype construction and data-quality assessment before statistical modelling.

These skills are relevant to larger injury and perinatal EHR projects. This project itself does not construct pregnancies, link mothers and children, measure neurodevelopment, or estimate causal effects.

## What the workflow does

| Component | Implementation | Why it matters |
|---|---|---|
| Code definition | Complete valid S00-S09 codes from CDC/NCHS FY2016-FY2020; initial-treatment subset | Makes case ascertainment reproducible and separates treatment phases |
| Code normalization | Retains the raw code; removes dots/whitespace and standardizes case; retains X | Avoids formatting-related missed matches |
| Diagnostic version | Uses ICD-10 records for this phenotype; audits ICD-9 and missing versions | Prevents ICD-9-only visits from becoming false non-cases |
| Diagnosis aggregation | Reduces multiple diagnosis rows to one record per ED stay | Prevents counting diagnoses as visits |
| Table linkage | Checks stay ownership and joins on subject_id plus stay_id | Keeps different visits by the same patient separate |
| Missingness and duplicates | Audits missing fields, unknown head-like codes, orphan records and repeated rows | Avoids silently assuming that missing information means absence of injury |
| Definition comparison | Compares any-position and first-listed definitions on the same evaluable denominator | Shows dependence of case capture on the operational definition |
| Reproducibility | Base R scripts, source metadata, synthetic fixtures, assertions and session information | Allows the workflow to be reviewed without restricted data access |

## Data structure and linkage

The intended real input is **MIMIC-IV-ED v2.2**, used locally under the user's PhysioNet access agreement. The three files should come from the same ED release.

| Input | Unit | Fields used |
|---|---|---|
| `diagnosis.csv.gz` | A coded diagnosis within an ED stay | subject_id, stay_id, seq_num, icd_code, icd_version |
| `edstays.csv.gz` | An ED stay | subject_id, stay_id, hadm_id, intime, outtime, gender, disposition |
| `triage.csv.gz` | Triage information for an ED stay | subject_id, stay_id, acuity |

```mermaid
flowchart TD
  D["Diagnosis rows"] --> N["Normalize and match codes"]
  N --> S["One diagnosis summary per stay"]
  E["ED stays"] --> C["One cohort row per ED stay"]
  S --> C
  T["Triage information"] --> C
```

`subject_id` identifies a person, `stay_id` identifies an ED visit, and `hadm_id` links a subsequent hospital admission when present. The main analysis unit is an **ED stay**, not a person. Repeated visits are retained and unique people are counted separately.

The script selects the fields it uses and removes rows that are identical across those fields. It stops on conflicting duplicate stay records or conflicting subject IDs. Child records without a corresponding ED stay are counted and omitted from linkage. A left join keeps ED stays without triage records; valid acuity is not an eligibility requirement.

## Operational definitions

- **Any-position:** at least one initial-treatment S00-S09 code in any ED diagnosis position.
- **First-listed:** at least one such code with `seq_num == 1`.
- **Initial treatment:** valid initial-encounter codes in the official annual files. The supplied union contains 580 A codes and 85 B codes. This phase does not establish a first-ever injury or a first observed visit.
- **Head injury:** S00-S09, including injuries of the scalp, face, eye and intracranial structures. This is neither a TBI-specific phenotype nor the complete CDC injury surveillance definition.

The unique codelists contain 665 initial-treatment codes and 1,995 codes across all phases. Public source files, parsing rules and annual provenance are documented in [CODELIST_PROVENANCE.md](docs/CODELIST_PROVENANCE.md). The annual history file is for audit; do not join its repeated yearly rows directly to patient diagnoses.

### Eligibility and uncertainty

The pipeline first builds a cohort of **all ED stays**. A stay needs a nonempty ICD-10 diagnosis to evaluate the any-position definition and a nonempty first-listed ICD-10 diagnosis to evaluate the first-listed definition.

If an unrecognized S00-S09-like code could change a negative classification, that classification remains `NA`. A known positive match still establishes a positive classification. ICD-9-only stays, absent diagnosis records and missing first positions are handled explicitly rather than forced to negative. Known subsequent-treatment or sequela codes do not qualify for the initial-treatment definition.

The primary comparison includes only stays with nonmissing status under **both** definitions. Any-position cases outside this common denominator are retained in the broader head-injury cohort and reported separately. Other ICD-10 codes are not validated against the entire ICD dictionary in this demo.

The `no_initial_head_code` descriptive group means no code meeting this operational definition. It does not prove that the patient had no injury, and is not designated a causal control group.

### Descriptive summaries

The main comparison reports case counts, additional other-position cases and first-listed case retention relative to any-position cases. Retention is **not clinical sensitivity**: neither definition is a gold standard.

Characteristics are summarized for three disjoint groups: first-listed cases, cases identified only at other positions, and visits without an initial head-injury code. Reported fields include acuity categories and missingness, presence of a linked hospital admission (`hadm_id`), and ED length of stay. ESI acuity 1 indicates highest priority and 5 lowest priority; it is not an anatomical injury severity score. No hypothesis tests or causal models are fitted.

## Run in RStudio

No additional packages or database server are required. The scripts use base R and read compressed CSV files directly into memory. For data exceeding available memory, database-backed extraction would be a separate extension.

1. Open `MIMIC_ED_Head_Injury_Demo.Rproj` so the working directory is the project root.
2. Keep `DATA_MODE <- "synthetic"` in `run_demo.R` and run:

```r
source("run_demo.R", encoding = "UTF-8")
source("tests/run_checks.R", encoding = "UTF-8")
```

3. To analyze your authorized local files, edit the two configuration lines in `run_demo.R`:

```r
DATA_MODE <- "mimic"
MIMIC_DATA_DIR <- "D:/MIMIC/ed"  # Your local folder, using forward slashes
```

Then rerun `source("run_demo.R", encoding = "UTF-8")`. The directory must contain exactly one CSV or compressed CSV for each of diagnosis, edstays and triage. The script does not download patient data.

To rebuild only the public code lists from CDC/NCHS:

```r
Sys.setenv(HEAD_INJURY_SKIP_AUTORUN = "1")
source("R/01_build_head_injury_codelist.R", encoding = "UTF-8")
build_head_injury_codelist(output_dir = "codelists")
```

See [the Chinese walkthrough](docs/START_HERE_zh.md) for a step-by-step explanation of the joins and output files.

## Outputs and public example

| Output | Meaning |
|---|---|
| `cohort_flow.csv` | ED stays at each eligibility/definition step; the final all-evaluable count is a separate branch |
| `definition_comparison.csv` | Two case counts using the same denominator |
| `definition_contrast.csv` | Additional cases and first-listed retention |
| `descriptive_summary.csv` | Counts, missingness and ED duration by disjoint group |
| `acuity_distribution.csv` | Acuity 1-5 and missing/invalid category, with denominators |
| `data_quality_checks.csv` | Duplicate, orphan, missingness, coding and timing checks |
| `unmatched_head_codes.csv` | Head-like codes requiring local review |
| `report.md` and `sessionInfo.txt` | Run summary and R environment |
| `ed_cohort_all.rds` / `head_injury_cohort.csv` | Local patient-level outputs, created only in real-data mode |

The included [synthetic report](example_outputs/report.md) uses 17 invented ED stays from 16 invented people. Ten stays are evaluable for both definitions: 6 meet the any-position definition and 5 meet the first-listed definition. There are 8 any-position cases overall; 2 have an unevaluable first-listed definition. These deliberately constructed counts illustrate the workflow and **must not be presented as clinical findings**.

Real-data results are written to `outputs/private/`, which is excluded from Git. Both row-level outputs and aggregate output files stay local by default. Review any aggregate material under the applicable data-use requirements before manually including it in a public presentation or repository. Do not copy raw records, patient identifiers, row-level exports or patient-data screenshots into the repository. The public `example_data/` and `example_outputs/` directories are reserved for the invented examples.

## Verification and limitations

The pipeline, gzip reader, public example, tests and local-output branch were executed in R 4.6.0 via WebR using synthetic inputs. Tests cover repeated visits, duplicate rows, code normalization, B-phase codes, later-treatment exclusions, unknown codes, missing triage, missing first positions, invalid durations and empty datasets. Conflicting joins are required to stop. See [test_results.txt](example_outputs/test_results.txt).

The full restricted MIMIC data were not run during development. Real-data record counts, performance and quality issues need local verification. This is an in-memory implementation, not a demonstration of production database engineering or SQL proficiency.

ED diagnoses are billing diagnoses assigned after discharge. `seq_num` expresses approximate priority, so first-listed status is not a validated measure of the principal clinical problem. Acuity is measured at triage; later billing diagnoses are not prospective predictors available at that time. A relationship between these fields is descriptive and may reflect coding, utilization and clinical factors.

MIMIC dates are shifted. Within-patient ordering and intervals can be used, but the displayed year should not be used to assign an ICD fiscal-year edition. The historical codelist union supports matching without asserting every code was valid throughout the observation period. Abnormal or missing durations are flagged; negative durations become missing, while long positive durations are flagged for review without automatic trimming.

These three tables do not supply a complete age, pregnancy, mother-child or longitudinal neurodevelopmental phenotype. No chart-based validation, population incidence estimation or causal interpretation is claimed. Any later regression would also need to address repeated visits and an explicit analysis design.

## Sources

- [MIMIC-IV-ED v2.2 dataset and citation](https://physionet.org/content/mimic-iv-ed/2.2/): Johnson AEW et al. MIMIC-IV-ED (version 2.2), PhysioNet, 2023. DOI: [10.13026/5ntk-km72](https://doi.org/10.13026/5ntk-km72).
- Official table documentation: [diagnosis](https://mimic.mit.edu/docs/iv/modules/ed/diagnosis.html), [edstays](https://mimic.mit.edu/docs/iv/modules/ed/edstays.html), [triage](https://mimic.mit.edu/docs/iv/modules/ed/triage.html).
- [CDC/NCHS historical ICD-10-CM releases](https://archive.cdc.gov/www_cdc_gov/nchs/icd/comprehensive-listing-icd-10-cm-files.htm) and [FY2020 official guidelines](https://ftp.cdc.gov/pub/Health_Statistics/NCHS/Publications/ICD10CM/2020/10cmguidelines-FY2020_final.pdf).
- [PhysioNet data-use agreement](https://physionet.org/content/mimic-iv-ed/view-dua/2.2/).

The public code lists retain official English descriptions; inclusion rules and Chinese category translations are project additions. No CDC endorsement is implied.
