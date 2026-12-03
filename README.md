# Head-injury cohort construction 

This R project implements a reproducible workflow for identifying head-injury-related emergency department (ED) visits from ICD-10-CM diagnoses, linking diagnosis records to ED stays and triage information, and examining how a first-listed versus any-position diagnosis definition changes case ascertainment.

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

## Sources

- [MIMIC-IV-ED v2.2 dataset and citation](https://physionet.org/content/mimic-iv-ed/2.2/): Johnson AEW et al. MIMIC-IV-ED (version 2.2), PhysioNet, 2023. DOI: [10.13026/5ntk-km72](https://doi.org/10.13026/5ntk-km72).
- Official table documentation: [diagnosis](https://mimic.mit.edu/docs/iv/modules/ed/diagnosis.html), [edstays](https://mimic.mit.edu/docs/iv/modules/ed/edstays.html), [triage](https://mimic.mit.edu/docs/iv/modules/ed/triage.html).
- [CDC/NCHS historical ICD-10-CM releases](https://archive.cdc.gov/www_cdc_gov/nchs/icd/comprehensive-listing-icd-10-cm-files.htm) and [FY2020 official guidelines](https://ftp.cdc.gov/pub/Health_Statistics/NCHS/Publications/ICD10CM/2020/10cmguidelines-FY2020_final.pdf).
