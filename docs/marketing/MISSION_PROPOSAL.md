# Proposal: Pastor Report Church Management App

Prepared for: Mission Executive Committee / Mission Administration  
Prepared by: HaweeInc.  
App version: 3.0.8+19

## Executive Summary

Pastor Report is a digital church management and reporting application designed for the operational needs of a mission, district, local church, and pastoral worker. The app helps pastors, church treasurers, and mission administrators submit reports, manage pastoral activities, coordinate events, monitor church finances, and maintain organized mission-wide records.

The proposed implementation will help the mission move from fragmented manual reporting toward a centralized, role-based, and auditable digital workflow. This improves timeliness, data visibility, accountability, and administrative decision-making while reducing duplicated work across churches, districts, and mission departments.

## Purpose of the Proposal

This proposal recommends that the mission adopt Pastor Report as a mission-wide reporting and management platform. The goal is to support pastors, church treasurers, district pastors, ministerial leadership, and mission administrators with one consistent digital system for monthly reports, activity logs, financial submissions, church hierarchy management, and communication of events.

## Current Challenges

Many missions rely on a mixture of paper forms, spreadsheets, messaging apps, and manual follow-up to collect reports from pastors and churches. This can create several challenges:

- Late or missing monthly pastoral reports
- Difficulty viewing mission-wide reporting progress
- Repeated manual compilation of Borang B and financial data
- Limited visibility into district and church-level activity
- Inconsistent record formats across churches
- Higher risk of lost files or incomplete information
- Delays in administrative decision-making
- Extra workload for secretaries, treasurers, district pastors, and mission officers

Pastor Report addresses these challenges by creating a structured digital reporting environment with clear roles and permissions.

## Proposed Solution

Pastor Report will serve as a centralized digital platform for:

- Pastoral activity logging
- Monthly Borang B submission
- Church financial reporting
- Treasurer FAM reporting
- Mission, region, district, and church hierarchy management
- User and role management
- Mission-wide event coordination
- Appointments and personal task tracking
- Department resources and shared links
- Report export to PDF and Excel

The app is built with Flutter and Firebase, allowing deployment across Android, iOS, web, and desktop platforms. This makes it suitable for users in different ministry contexts, including pastors in the field, church treasurers, office staff, and mission administrators.

## Key Benefits to the Mission

### 1. Faster Monthly Reporting

Pastors can submit Borang B reports digitally, with month-by-month data entry and auto-save support. Mission leaders can view submitted reports without waiting for manual compilation.

### 2. Improved Financial Accountability

Church treasurers can submit monthly financial reports and FAM details through a structured workflow. Administrators can review, filter, export, and approve reports by church, district, region, mission, and month.

### 3. Clear Role-Based Access

The app supports role-based access for super admins, admins, mission admins, ministerial secretaries, directors, officers, editors, district pastors, church treasurers, and users. Each role receives access appropriate to its responsibility.

### 4. Centralized Mission Data

Regions, districts, churches, staff records, location requests, mission assignments, and shared resources can be managed in one system. This reduces duplication and improves consistency.

### 5. Better Leadership Visibility

Mission administrators and ministerial secretaries can view reports across the mission. District pastors can focus on district-level reporting. Church treasurers can focus on local financial submissions.

### 6. Field-Friendly Offline Support

Firestore offline persistence allows users to continue working when internet access is unstable. Data syncs when connection is restored.

### 7. Exportable Records

Reports can be exported to PDF and Excel where supported, helping the mission preserve formal records and share summaries with relevant committees.

## Main App Modules

| Module | Description | Primary Users |
|---|---|---|
| Authentication and Onboarding | Email/password registration, email verification, role selection, and location selection | All users |
| Borang B Monthly Report | Digital pastoral monthly report with list and export views | Pastors, ministerial secretary, admins |
| Pastoral Activities | Activity logging, editing, deleting, and export | Pastors, district pastors |
| Financial Reporting | Monthly church financial report and approval workflow | Church treasurers, admins |
| FAM Form | Detailed Financial Accounting Method form | Church treasurers |
| Admin Dashboard | Mission-wide management and reporting overview | Admins, mission admins |
| Church Hierarchy | Region, district, church, mission, and staff management | Mission administrators |
| Events and Calendar | Local and mission-wide events | Pastors, admins, users |
| Appointments and To-Do | Personal ministry organization tools | Pastors and users |
| Departments and Resources | Department links and shared resources | Users, department managers, admins |
| Profile and Settings | Profile photo, display name, theme, and account settings | All users |

## Role-Based Governance

Pastor Report includes ten role levels:

| Role | Level | Suggested Use |
|---|---:|---|
| Super Admin | 5 | Overall system administration |
| Admin | 4 | Mission-wide user, data, and report management |
| Mission Admin | 3 | Staff and user management within a mission |
| Ministerial Secretary | 3 | Mission-wide Borang B access and review |
| Director | 3 | Mission-level read/write access |
| Officer | 3 | Mission-level read-only access |
| Editor | 2 | Content editing within assigned mission |
| District Pastor | 2 | District-level pastoral oversight |
| Church Treasurer | 1 | Church financial report submission |
| User | 1 | Personal reports and own records |

This structure allows the mission to preserve administrative control while giving local users access to the tools they need.

## Security and Data Protection

The app uses Firebase Authentication and Firestore security rules to restrict access by identity, role, and mission scope. Users can access only the data appropriate to their role and assignment.

Recommended deployment practices:

- Keep Firebase configuration files out of public source control
- Restrict Firebase API keys by app, platform, and authorized domains
- Review Firestore security rules before production launch
- Assign super admin access only to approved mission technology or administrative staff
- Maintain a clear user approval workflow
- Review data access periodically

## Implementation Plan

### Phase 1: Preparation

- Confirm mission requirements and reporting workflow
- Confirm roles and approval structure
- Prepare Firebase project and deployment environment
- Import mission, region, district, church, and staff data
- Configure security rules and admin accounts

Estimated duration: 1 to 2 weeks

### Phase 2: Pilot Launch

- Select pilot districts and churches
- Train pastors, treasurers, and administrators
- Collect Borang B and financial reports for one reporting cycle
- Gather feedback from pilot users
- Refine workflows and access permissions

Estimated duration: 1 month

### Phase 3: Mission-Wide Rollout

- Onboard all pastors, treasurers, and mission staff
- Provide user guides and training sessions
- Monitor adoption and reporting completion
- Provide support during first full reporting cycle

Estimated duration: 1 to 2 months

### Phase 4: Ongoing Support and Improvement

- Monitor app usage and report completion
- Review feature requests
- Maintain Firebase rules and app updates
- Add future enhancements based on mission priorities

Ongoing after rollout

## Training Plan

Recommended training sessions:

- Session 1: Mission administrators and super admins
- Session 2: Ministerial secretary, directors, officers, and district pastors
- Session 3: Pastors submitting Borang B and activity reports
- Session 4: Church treasurers submitting financial reports

Training should include live demonstrations, practice submissions, role-based exercises, and a simple support channel for questions during the first reporting cycle.

## Success Measures

The mission can measure success through:

- Percentage of pastors submitting Borang B on time
- Percentage of treasurers submitting monthly financial reports on time
- Reduction in manual report compilation time
- Number of active churches and districts using the system
- User onboarding completion rate
- Accuracy and completeness of church hierarchy data
- Administrative satisfaction after each reporting cycle

## Resource Requirements

The mission should prepare:

- Firebase project and hosting environment
- Approved administrators for user management
- Accurate mission, region, district, church, and staff data
- Training schedule and support contact
- Internal policy for report deadlines and approval responsibilities
- Device/browser access for pastors, treasurers, and administrators

## Risks and Mitigation

| Risk | Mitigation |
|---|---|
| Users may be unfamiliar with digital reporting | Provide role-based training and simple guides |
| Internet access may be inconsistent | Use offline persistence and sync when online |
| Data may be incomplete during setup | Begin with verified church and staff import files |
| Access may be assigned incorrectly | Use admin approval and periodic role review |
| Users may continue using old workflows | Set a clear reporting policy and transition timeline |

## Recommendation

It is recommended that the mission approve a pilot implementation of Pastor Report, beginning with selected districts and churches before expanding mission-wide. A pilot allows the mission to validate the workflow, train key users, and refine administrative processes before full deployment.

With proper setup, training, and governance, Pastor Report can become a practical digital tool for improving reporting discipline, financial accountability, pastoral oversight, and mission-wide coordination.

## Proposed Decision

The Mission Executive Committee is requested to:

1. Approve the pilot implementation of Pastor Report.
2. Appoint mission administrators and pilot district representatives.
3. Authorize preparation of Firebase infrastructure and initial data import.
4. Schedule training for pastors, treasurers, and administrative staff.
5. Review pilot results after one full reporting cycle.

