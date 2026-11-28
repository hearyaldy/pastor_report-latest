Here is a comprehensive **System Requirements Document (SRD)** specifically designed to be shared with Claude, ChatGPT, or a developer to build your centralized system. It maps out the shared database structure and details how each department's unique reports should be dynamically generated.

---

# 📝 SYSTEM REQUIREMENTS & SPECIFICATION DOCUMENT

**Project Title:** Centralized Church Data & Reporting Management System

**Client / Context:** Seventh-day Adventist Mission of Sabah

**Target AI Developer:** Claude

---

## 1. Project Objective & Vision

The goal is to eliminate manual, repetitive paperwork from four separate church departments by building a **single, unified database (Central Data Form)**.

Users will input data once into a dynamic, centralized interface, and the system must dynamically filter, query, and generate individual, department-specific reports that perfectly match the original layout requirements of the following forms:

1. `KANAK-KANAK  BORANG A CHM BORANG LAPORAN STATISTIK (2).docx`

2. `PENATALAYANAN  Borang AP LAPORAN PENATALAYANAN - diisi oleh Bendahari Gereja Setempat.docx`

3. `PENATALAYANAN  Borang BP Laporan PEMIMPIN Pel. PENATALAYANAN Gereja.docx`

4. `SSPM  Borang A Gereja Laporan Jabatan SSPM.docNEW.doc`
5. `SSPM  Borang B SS NEW.doc`
6. `WANITA  BORANG LAPORAN AKTIVITI PELAYANANWANITA SUKU TAHUN (3).pdf`

7. `KANAK-KANAK  BORANG B & C CHM LAPORAN STATISTIK_PKK DAERAH DAN WILAYAH.xlsx`

---

## 2. Centralized Database Architecture (Unified Schema)

To avoid data redundancy, Claude should create a relational database (or flat tabular structure with strict conditional logic) consisting of four interconnected data dimensions.

### A. Core Metadata (Global Filters)

Every transaction or record log *must* attach to these global attributes:

* `Tahun` (Year): e.g., 2026


* `Suku Tahun / Kuartal` (Quarter): Choice of Q1, Q2, Q3, Q4


* `Wilayah` (Region): Dropdown list


* `Daerah` (District): Dropdown list


* `Gereja` (Local Church Name): Text/Dropdown


* `Tarikh Laporan` (Submission Date)


* `User_Profile`: Name, Role, Phone Number



### B. Shared Demographics Data Module

This section consolidates membership counts tracked by both **Sabbath School (SSPM)** and **Children's Ministries**.

* `Count_0_2_years` (Bayi)


* `Count_3_5_years` (Tadika)


* `Count_6_9_years` (Kanak-Kanak)


* `Count_10_12_years` (Remaja)


* `Count_13_14_years` (Pra-Belia)


* `Count_Belia_15_18`
* `Count_Dewasa_Muda_19_35`
* `Count_Dewasa_36_Plus`

### C. Unified Activities & Spiritual Metrics Module

A shared ledger where any department can record an event, program, or spiritual result.

* `Department_Owner`: (Children / Stewardship / SSPM / Women)


* `Activity_Category`: Dropdown (KKR, Small Group/Kelompok Kecil, Seminar/Latihan, Outreach/Pelmas, Corporate Worship, Visitation/Lawatan)


* `Activity_Name`: String Text field (e.g., "APTA", "EnditNow", "Global Children's Day")


* `Count_SDA_Participants`: Integer


* `Count_Non_SDA_Participants`: Integer


* `Baptisms_Resulting`: Total conversions from this activity


* `Bantuan_Given_Count`: Financial/Physical aid count



### D. Financial Ledger Module

Exclusively used for Church Treasurer (Bendahari) metrics.

* `Month_Index`: (Bulan 1, Bulan 2, Bulan 3 of the quarter)


* `Tithe_Amount`: Decimal currency (RM)


* `Tithe_Givers`: Integer


* `Offering_Amount`: Decimal currency (RM)


* `Systematic_Givers`: Integer



---

## 3. Department-Based Report Generation Logic

When a user selects a specific report to generate, Claude should follow these data-mapping rules:

### 1️⃣ Report: Pelayanan Kanak-Kanak (Borang A)

* **Source Data:** Metadata + Demographics (Under 15) + Activities Ledger.


* **Filter Logic:** Filter where Age brackets are $<15$, and select Activities where `Activity_Name = "APTA"` or `Activity_Category` belongs to Kids Outreach.


* **Unique UI Fields to Render:**
* APTA stats (SDA vs. Non-SDA families)


* Kids in Discipleship (KID) family enrollment metrics


* Family Worship regularity statistics (`Kebaktian Keluarga secara tetap`)





### 2️⃣ Report: Penatalayanan (Borang AP - Bendahari)

* **Source Data:** Metadata + Financial Ledger Module.


* **Filter Logic:** Isolate `Tahun` and `Kuartal`. Map fields strictly to the 3-month breakdown structure.


* **Unique UI Fields to Render:**
* A 12-row structured table mapping Tithe (RM), Tithe Givers, Offerings (RM), and Systematic Givers across Month 1, Month 2, and Month 3.





### 3️⃣ Report: Penatalayanan (Borang BP - Pemimpin)

* **Source Data:** Metadata + Activities Ledger.


* **Filter Logic:** Filter where `Department_Owner = "Stewardship"`.


* **Unique UI Fields to Render:**
* Church member employment breakdown: Permanent employment (`Pekerjaan tetap`), Self-employed (`Bekerja sendiri`), Unemployed (`Belum mempunyai pekerjaan`).


* Stewardship sermons delivered, Seminars hosted, and family visitation tallies.





### 4️⃣ Report: Pelayanan Wanita (Borang Suku Tahun)

* **Source Data:** Metadata + Activities Ledger.


* **Filter Logic:** Filter where `Department_Owner = "Women"`.


* **Unique UI Fields to Render:**
* Segment activities cleanly into the **6 Core Strategic Pillars**: Leadership Training, Literacy Initiatives, Poverty Alleviation, Health Risk Awareness, Workload Management, and Abuse (EnditNow Campaign).


* Special event toggles for global calendar days: Women’s World Day of Prayer, Women’s Ministries Emphasis Day.


* Welfare statistics: Medical/hospital visits, community cleaning, and aid donation tallies.





### 5️⃣ Report: Jabatan SSPM (Borang A & B)

* **Source Data:** Metadata + Full Demographics + Activities Ledger.
* **Filter Logic:** Filter where `Department_Owner = "SSPM"`.
* **Unique UI Fields to Render:**
* Total Active Sabbath School Members.
* Total active Small Groups/Kelompok Kecil active during the half-year or quarter.
* Reclaimed Church Members (`Anggota yang dimenangi semula`).



---

## 4. Technical Guidance for Claude

> ### 💡 Instruction Note for the AI Developer
> 
> 
> When programming this system (whether via Python/Pandas, a web application, or a Retool/PowerApps setup), ensure you build a **relational interface**.
> * Do not create 6 separate forms for the users to type into. Create **one dynamic data capture screen** with smart contextual visibility based on the user's role.
> * Ensure all numerical strings are strictly formatted: monetary values default to `RM` with two decimal precision, and demographic values default to non-negative integers.
> 
> 
> * Build a global export engine using libraries like `python-docx`, `openpyxl`, or a PDF generator so that clicking "Export [Department Name] Report" will correctly inject the combined data directly into clean layout layouts matching the original physical documents.
> 
> 

---

### Instructions for deployment:

1. Copy the Markdown code blocks above.
2. Paste it directly into Claude.
3. Add a conversational prompt like: *"Claude, please use this design document to generate the complete system implementation code (or backend Python data framework) for this centralized church dashboard."*