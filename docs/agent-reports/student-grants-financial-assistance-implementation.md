# Student Grants & Financial Assistance — implementation record

## Purpose and institutional fit

Soran University is a public university. Its published student information says regular undergraduate study is tuition-free and describes a monthly grant that varies by students' geographical residence, with dormitory accommodation for students from distant locations. The KRG's public higher-education report separately documents the Darmalla student financial-assistance programme and boarding-section expenditure. The federal government's published legislation also provides a framework for grants to students from limited-income families.

Sources reviewed:
- Soran University, Faculty of Education, Fees, Funding and Living Costs: https://edu.soran.edu.iq/students/fees-funding-and-living-costs
- KRG, Higher Education and Scientific Research in the Kurdistan Region: Data and Statistics 2020–2024 (published 28 Dec 2025): https://gov.krd/dmi-en/publications/news-service
- Iraqi Official Gazette, student grant instructions (Issue 4486, 9 Apr 2018): https://moj.gov.iq/upload/pdf/%D9%82%D8%A7%D9%86%D9%88%D9%86%20%D9%85%D9%86%D8%AD%D8%A9%20%D8%B7%D9%84%D8%A8%D8%A9%20%D8%A7%D9%84%D8%AC%D8%A7%D9%85%D8%B9%D9%8A%D8%A7%D8%AA%20%D9%88%D8%A7%D9%84%D9%85%D8%B9%D8%A7%D9%87%D8%AF%20-%20Copy_256.pdf
- Soran University, Student Dormitories Policy: https://main.soran.edu.iq/public/about/policies/student-dormitories

The public sources describe different grant programmes and rules. Their amounts and eligibility conditions are not assumed to be interchangeable. No grant amount, income threshold, residence tier, or eligibility rule is hardcoded.

## Implemented foundation

- Replaces the Scholarships navigation placeholder with Student Grants & Financial Assistance.
- Adds configurable programme records: programme type, funding source and organisation, who administers payment, academic year, payment frequency, optional default amount, currency, effective dates, and official source reference.
- Adds records of externally approved student awards linked to existing student and optional enrollment records. The approval reference identifies the source authorization; the app does not claim to implement an internal maker-checker approval workflow.
- Monetary values are passed and stored as exact decimal strings; recurring award amounts are per scheduled payment period, while one-time programme amounts are total awards.
- Captures an optional policy-defined eligibility category/tier (for example, a university-defined residence tier) without hardcoding category names, and requires eligibility and approval reference identifiers. It does not collect household income documents or other sensitive evidence files.
- Adds disbursement evidence with payer classification, payment channel, date/period, payment reference and source reference.
- Supports separate classification of university-administered payments, direct government/external-funder payments, and record-only programmes.
- Adds English, Kurdish and Arabic interface text with RTL support.
- Adds permission-protected APIs and database RPCs, with PostgreSQL regression tests wired into the repository's disposable-database CI harness.

## Security and accounting boundaries

- All three tables have RLS enabled and forced. Authenticated direct table writes are revoked; the app uses permission-checked RPCs.
- Read access requires both student grant view permission and the existing student-finance view permission at the API/module boundary.
- Programme management, award recording and disbursement recording use separate permissions. New permissions are registered but are not automatically assigned to existing roles; role access is configured separately in Settings & Users.
- Database functions validate programme status, student status, academic-year enrollment match, currency, dates, payer type, recurring payment periods and required source/approval references. Disbursement recording locks the award row and prevents payments from exceeding the approved amount for the covered period (or the total one-time award).
- Grant payment evidence is append-only. Audit events record changed-field names, not student identity or document contents. Payment records do not initiate transfers or create journal entries.
- This module does not initiate bank/cash payments, calculate legal eligibility, decide grant amounts, post journal entries, or create accounting liabilities automatically.
- It does not duplicate tuition fee discounts/waivers, which remain in Tuition & Installments.
- Dormitory allocation and occupancy remain outside this financial-support register; the dormitory support category can track a documented financial programme only.
- No production database migration or production data change is part of this code work.

## Outstanding verification

The implementation is on `dev/student-grants-financial-assistance`. CI must validate migration syntax, PostgreSQL security regressions, app tests, typecheck, lint and production build before a pull request can be considered.
