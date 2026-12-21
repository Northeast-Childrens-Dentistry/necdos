# NECD field storage

One source of truth for the practice details that go onto forms, emails and API sign-ups.
A script fills any fillable PDF from these files, using one alias table per form.

## Files

| File | One row per | Used for |
|---|---|---|
| practice.csv | field (key, value) | Legal name, group NPI, tax ID, TPI, addresses, contacts |
| locations.csv | office | Address, phone, fax, email, location NPI/TPI |
| providers.csv | dentist | NPI, license, DEA, TPI, CAQH, privileges |
| payers.csv | insurance plan | Payer IDs, rep contacts, portal, API sign-up status |
| aliases/<form>.csv | form field | Maps a form's field name to our field, with a transform |

## Alias tables

`source` points at a field: `practice.group_npi`, `location.phone`, `provider.individual_npi`, `patient.date_of_birth`.
Join two with `+`. `transform` options: `join_space`, `date_mm/dd/yyyy`, `checkbox_yes`, or blank.
Copy `aliases/_template.csv` for each new form and name it after the form.

## Rules

- Patient data never goes in these files. Patients come from CareStack at fill time.
- Tax ID and DEA numbers: fill on the encrypted mini PC (or laptop) only; never commit them to git or send them by email.
- DEA number only on forms that truly ask for it.
- These committed files are blank templates: only public details (office phones, emails, payer IDs) are filled in.
- When the mini PC is built, the filled copies live on the box and get added to `.gitignore`, so identifiers never land in git.
