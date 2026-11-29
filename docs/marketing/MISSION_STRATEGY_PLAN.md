# Strategy Plan: Pastor Report and Centralized Department Reporting

Prepared for: Mission Administration / Executive Committee  
Prepared by: HaweeInc.  
Purpose: Adoption, rollout, and growth strategy for Pastor Report as a mission-wide digital reporting platform

## 1. Strategic Direction

Pastor Report should be positioned as more than a mobile app. It should be presented as the mission's digital reporting and church management platform.

The strategy is to begin with the strongest existing modules, then expand into the wider centralized department reporting system described in the SRD:

- Phase 1: Stabilize and pilot the current Pastor Report app
- Phase 2: Roll out mission-wide pastoral and treasury reporting
- Phase 3: Add centralized department reporting for Children, Stewardship, SSPM, and Women's Ministries
- Phase 4: Build executive dashboards and long-term analytics

The core message to the mission should be:

> Input data once, generate the reports needed by pastors, treasurers, departments, districts, and mission leaders.

## 2. Strategic Objectives

### Objective 1: Reduce Manual Reporting Work

Replace repeated paper forms, spreadsheets, and WhatsApp-based submissions with structured digital forms.

Success indicators:

- Fewer manual report compilations
- Faster submission cycles
- Lower duplicate data entry
- Better report completeness

### Objective 2: Improve Mission-Wide Visibility

Give mission leaders a clearer picture of pastoral work, financial reporting, departmental activity, church participation, and district performance.

Success indicators:

- Admins can filter reports by year, quarter, month, region, district, church, and department
- Reports are available from one system
- Leadership can review submission status quickly

### Objective 3: Strengthen Accountability

Use role-based access, approval workflows, and exportable reports to support responsible ministry and financial governance.

Success indicators:

- Users are assigned correct roles
- Reports have submission dates and ownership
- Admins can review, approve, and export reports
- Access is scoped by mission, district, church, and role

### Objective 4: Build a Shared Central Data Form

Develop one unified reporting structure that supports multiple departments instead of building separate isolated forms.

Success indicators:

- Shared metadata for year, quarter, region, district, church, and user profile
- Shared demographics module
- Shared activities and spiritual metrics ledger
- Financial ledger for treasurer reporting
- Department-specific reports generated from shared data

## 3. Target Stakeholders

| Stakeholder | Main Need | Strategy |
|---|---|---|
| Mission President / Secretary / Treasurer | Decision-ready mission data | Present dashboard, compliance, and accountability benefits |
| Ministerial Secretary | Borang B reporting visibility | Highlight pastoral report tracking and export |
| Department Directors | Department-specific reports | Show centralized data feeding department forms |
| District Pastors | District-level oversight | Provide district report filters and follow-up lists |
| Church Pastors | Simple monthly reporting | Keep forms clear, mobile-friendly, and auto-saving |
| Church Treasurers | Financial submission workflow | Provide structured monthly/FAM reporting and exports |
| Local Church Officers | Easy department reporting | Use guided forms and dropdowns |
| IT/Admin Team | Maintainable secure platform | Provide Firebase setup, rules, backups, and documentation |

## 4. Product Strategy

### Current Product Core

The current Pastor Report app should be marketed around these ready modules:

- Authentication and onboarding
- Role-based access
- Borang B monthly pastoral report
- Pastoral activity logging
- Treasurer financial reporting
- FAM form
- Admin report overview
- Mission, region, district, and church management
- User and staff management
- Events, calendar, appointments, departments, and resources
- PDF and Excel export
- Offline support

### Next Product Expansion

The SRD should become the roadmap for the next major phase:

- Children Ministries reports
- Stewardship AP and BP reports
- SSPM Borang A and B
- Women's Ministries quarterly activity report
- Shared demographics database
- Shared activities ledger
- Department-specific export templates

The strongest strategic angle is not "many forms." The strongest angle is:

> One shared database that produces many official reports.

## 5. Data Strategy

### Unified Data Model

Every record should include global metadata:

- Year
- Quarter
- Month, where relevant
- Region
- District
- Church
- Submission date
- User profile
- Role
- Department owner

### Shared Data Modules

The platform should grow around four shared data modules:

| Data Module | Purpose |
|---|---|
| Core Metadata | Global filtering and report ownership |
| Demographics | Shared age and membership statistics |
| Activities and Spiritual Metrics | Events, participants, outreach, baptisms, visits, aid |
| Financial Ledger | Tithe, offering, givers, systematic giving, FAM data |

### Report Generation Strategy

The app should not ask users to fill the same data repeatedly. Instead:

1. Users submit central data once.
2. The system filters by department, period, church, district, or mission.
3. The export engine generates the required department report.

Priority export formats:

- PDF for official submission and sharing
- Excel for financial and statistical review
- DOCX later if exact department form layout is required

## 6. Implementation Roadmap

### Phase 1: Proposal and Approval

Estimated timeline: 2 to 4 weeks

Actions:

- Present proposal and slide deck to mission leadership
- Demonstrate current Pastor Report features
- Confirm pilot scope
- Confirm pricing model
- Identify mission project owner
- Identify pilot districts and churches
- Agree on reporting deadlines and approval workflow

Deliverables:

- Approved pilot decision
- Named mission administrators
- Pilot church/district list
- Signed scope and pricing agreement

### Phase 2: Pilot Preparation

Estimated timeline: 2 weeks

Actions:

- Prepare Firebase production environment
- Review and deploy Firestore security rules
- Import mission, region, district, church, and staff data
- Create super admin and admin accounts
- Prepare training materials
- Confirm support channel
- Verify Firebase API key restrictions and source control hygiene

Deliverables:

- Production-ready app environment
- Imported organization structure
- Admin users configured
- Training schedule
- Support process

### Phase 3: Pilot Launch

Estimated timeline: 1 full reporting cycle

Recommended pilot group:

- 1 to 3 districts
- Selected pastors
- Selected church treasurers
- Ministerial secretary
- Mission admin users

Actions:

- Train users by role
- Collect Borang B reports
- Collect financial reports
- Test PDF/Excel exports
- Monitor support issues
- Track adoption and report completion

Deliverables:

- Pilot report completion dashboard
- User feedback list
- Issue and improvement log
- Pilot evaluation report

### Phase 4: Mission-Wide Rollout

Estimated timeline: 1 to 2 months after pilot

Actions:

- Onboard all pastors, treasurers, district pastors, and mission staff
- Run regional or district-based training
- Set official monthly reporting policy
- Provide simple quick-start guides
- Monitor first full mission reporting cycle

Deliverables:

- Mission-wide user onboarding
- First mission-wide Borang B reporting cycle
- First mission-wide financial reporting cycle
- Administrative review report

### Phase 5: Department Reporting Expansion

Estimated timeline: 2 to 4 months after mission-wide rollout

Actions:

- Review official department report forms
- Map each form field to the shared data model
- Build central data capture screen
- Build Children, Stewardship, SSPM, and Women's Ministries report generators
- Test exports against original form layouts
- Train department directors and local church officers

Deliverables:

- Central department data form
- Department report export engine
- Children Ministries report
- Stewardship AP and BP reports
- SSPM reports
- Women's Ministries quarterly report

### Phase 6: Analytics and Continuous Improvement

Estimated timeline: ongoing

Actions:

- Build mission dashboards
- Add district comparison views
- Track submission compliance
- Add trend reports by quarter and year
- Review user feedback quarterly
- Maintain security, backups, and app updates

Deliverables:

- Executive dashboard
- Quarterly ministry analytics
- Annual mission reporting summary
- Continuous improvement backlog

## 7. Adoption Strategy

### Start with Pain Points

When presenting to users, do not begin with technical features. Begin with their daily pain:

- Pastors do not want to repeat reports
- Treasurers need clear financial submission forms
- Department directors need reports on time
- Mission leaders need accurate summaries
- Admin staff need fewer manual follow-ups

### Use Champions

Choose early champions:

- One mission admin
- One ministerial secretary
- Two district pastors
- Several pastors
- Several treasurers
- One department director

Champions help test the workflow, answer practical questions, and encourage adoption.

### Train by Role

Avoid one big training for everyone. Train by job:

- Admin training
- Pastor training
- Treasurer training
- District pastor training
- Department director training

### Keep the First Pilot Narrow

Do not start with all departments at once. Start with:

- Borang B
- Pastoral activities
- Financial reporting
- Admin dashboard

Then expand into department reports after the mission trusts the system.

## 8. Pricing Strategy

The license attaches to the mission (the organization), not individual users — one license covers every pastor, treasurer, and admin under that mission. Pricing combines a one-time onboarding fee (real setup labor, scaled by mission size) with a recurring per-church subscription (hosting, maintenance, and support, scaled fairly across missions of very different sizes — a 2-church pilot and a 400-church mission should not pay the same flat rate).

### One-Time Onboarding & Setup

| Mission size | Setup fee |
|---|---:|
| Pilot (fewer than 20 churches) | RM 1,500 |
| Established (20+ churches) | RM 4,000 |

Includes:

- Firebase production setup and security rules review
- Data import (missions, regions, districts, churches, staff)
- Admin account setup
- Role-based training by job function
- Support through the first full reporting cycle

### Recurring Subscription

Billed per church in the mission, with a floor (so a tiny pilot still covers baseline support cost) and a cap (so a large mission's bill doesn't scale without limit).

| Plan | Rate per church / month | Floor | Cap (monthly) | Cap (annual, ~15% off) |
|---|---:|---:|---:|---:|
| Standard | RM 3.00 | RM 150 | RM 800 (~RM 9,600/yr) | RM 8,160/yr |
| Premium | RM 5.00 | RM 250 | RM 1,400 (~RM 16,800/yr) | RM 14,280/yr |

Standard includes core reporting (Borang B, pastoral activities, financial/treasurer reporting, admin, events, calendar). Premium adds the Quarterly Department Report builder (Children's Ministry, Stewardship, SSPM, Women's Ministries, and any future department — admin-configurable, no developer work required), PDF/Excel export of those reports, and Union/Mission-level management tools.

Example: a mission the size of Sabah or North Sabah today (260–400 churches) would land at the cap — RM 4,000 setup + RM 800–1,400/month (RM 9,600–16,800/year) depending on plan, versus paying per-church up to that point for smaller missions.

### Add-On Pricing

| Add-On | Suggested Charge |
|---|---:|
| Extra training session | RM 500 to RM 1,000 |
| Guided setup of a new department report (self-service in-app otherwise) | RM 500 to RM 1,500 |
| Annual security/data review | RM 2,000 |
| Dedicated support retainer | RM 1,000 to RM 2,500/month |

Note: earlier versions of this plan priced "new department module" and "custom report template" as bespoke development (RM 5,000–15,000). That's no longer accurate — the in-app Department Report Builder lets a mission admin create and edit a department's report fields themselves, with no developer involvement. The add-on above only covers cases where a mission wants hands-on help configuring it rather than doing it themselves.

## 9. Communication Strategy

### Message for Mission Leaders

Pastor Report gives mission leaders faster, cleaner, and more reliable reporting visibility across pastors, churches, districts, and departments.

### Message for Pastors

Pastor Report reduces repetitive paperwork and helps pastors submit monthly reports in an organized way.

### Message for Treasurers

Pastor Report provides a structured financial reporting workflow with exports and review support.

### Message for Department Directors

The centralized data model allows each department to generate its required report without asking churches to re-enter the same information many times.

## 10. Risk Management

| Risk | Impact | Mitigation |
|---|---|---|
| Users resist changing from paper or WhatsApp | Slow adoption | Start with pilot champions and simple training |
| Internet access is inconsistent | Delayed syncing | Use offline support and sync when online |
| Data is incomplete during setup | Poor reports | Verify church, district, and staff data before pilot |
| Roles are assigned incorrectly | Data access risk | Use admin approval and periodic role review |
| Scope becomes too broad too early | Delays and confusion | Start with current core modules, then expand |
| Department forms are complex | Export mismatch | Map every field before building templates |
| API keys or configs leak | Security concern | Keep configs ignored, restrict Firebase keys, review rules |

## 11. Governance Strategy

Recommended governance structure:

- Mission Sponsor: Approves direction and policy
- Project Owner: Coordinates rollout and decisions
- System Admin: Manages users, roles, and data
- Department Leads: Validate report requirements
- District Champions: Support pastors and churches
- Developer/Support Team: Maintains app and resolves issues

Recommended meeting rhythm:

- Weekly during pilot preparation
- Weekly during first pilot month
- Monthly during full rollout
- Quarterly after stabilization

## 12. Success Metrics

Track these metrics during pilot and rollout:

- Number of active users
- Number of onboarded churches
- Borang B submission percentage
- Financial report submission percentage
- Average submission delay
- Number of support issues
- Number of exported reports
- Admin time saved
- User satisfaction after training
- Department report readiness

Pilot success target:

- 80% of pilot users onboarded
- 80% of expected reports submitted digitally
- Export workflow validated
- Admins able to review reports without manual compilation
- User feedback collected and prioritized

## 13. Recommended Next Steps

1. Finalize the mission proposal.
2. Finalize the presentation deck.
3. Add this strategy plan as an appendix or separate supporting document.
4. Prepare a 10-minute live demo of the app.
5. Select pilot districts and users.
6. Confirm pilot pricing and support scope.
7. Prepare production Firebase setup and security review.
8. Run pilot training.
9. Launch pilot for one reporting cycle.
10. Review pilot results and approve mission-wide rollout.

## 14. Executive Summary for Presentation

Pastor Report should be introduced as a phased digital transformation initiative for the mission. The first phase focuses on pastoral and financial reporting, where the app already has strong functionality. The next phase expands into centralized department reporting using one shared database for Children Ministries, Stewardship, SSPM, and Women's Ministries.

This strategy reduces risk by starting small, proving value through a pilot, then expanding once users and leadership trust the system. The long-term value is a mission-wide data platform that reduces duplicate reporting, improves accountability, and gives leaders better information for ministry decisions.

