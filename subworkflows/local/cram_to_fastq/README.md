# CRAM to FASTQ conversion

```mermaid
flowchart TD
    A[CRAM and sample metadata] --> B[samtools collate and fastq]
    B --> C{single_end?}
    C -->|yes| D[Use other FASTQ]
    D --> E{Has reads?}
    E -->|yes| G[Emit reads channel]
    E -->|no| H[Fail conversion]
    C -->|no| I[Use paired R1 and R2 FASTQs]
    I --> J{Both files have reads?}
    J -->|yes| G
    J -->|no| H
    B -.-> K[Paired-end singletons and other are not surfaced]
    B -.-> L[Single-end R1/R2-flagged reads are not surfaced]
```

The subworkflow emits only the expected FASTQ layout on `reads`: category `other` for
single-end samples and the paired R1/R2 files for paired-end samples. It fails during
conversion if the expected output is empty, so downstream QC or orientation steps do
not have to diagnose an empty input first.

Follow-up edge case: paired-end reads without a matching mate are written by samtools
to its singleton output. This subworkflow currently neither emits nor reports those
reads; a future change could report the singleton count to users. Other samtools
categories and unexpected R1/R2 flags for single-end data are also not surfaced.
