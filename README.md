# MediCore Pharma

### Salesforce-Based Pharmaceutical Distribution & FEFO Inventory Management System

MediCore Pharma is a Salesforce-powered pharmaceutical distribution management solution designed to improve inventory accuracy, reduce medicine expiry losses, automate stock management, and streamline pharmaceutical distribution operations.

## Problem Statement

Pharmaceutical distributors face challenges in managing medicine batches, tracking expiry dates, allocating stock, and processing manufacturer return claims.

MediCore Pharma addresses these challenges through **First Expiry, First Out (FEFO)** inventory management, Salesforce automation, Apex business logic, and Lightning Web Components.

## Key Features

- **FEFO Inventory Management:** Prioritizes medicine batches with the earliest expiry dates.
- **Batch Expiry Tracking:** Monitors medicine expiry dates and identifies near-expiry and expired stock.
- **Automated Stock Management:** Supports stock reservations, purchase receipts, and inventory updates.
- **Order Validation:** Controls order processing and dispatch operations.
- **Return Claim Management:** Automates return claim creation and tracking.
- **Stock Alerts:** Identifies low-stock and near-expiry inventory.
- **Quality Control:** Supports quality inspection and stock-hold processes.
- **Product Recall Management:** Helps control stock affected by product recalls.
- **Inventory Dashboard:** Provides reports and visual insights into pharmaceutical distribution operations.

## Technology Stack

| Technology | Purpose |
|---|---|
| Salesforce Lightning Experience | User interface |
| Salesforce CRM | Data and business management |
| Apex | Backend business logic |
| Lightning Web Components (LWC) | Interactive user interface |
| Salesforce Flow | Process automation |
| SOQL | Salesforce data queries |
| Salesforce Reports & Dashboards | Data analysis and visualization |
| Salesforce CLI | Metadata management |
| Visual Studio Code | Development environment |
| Git & GitHub | Version control |

## Salesforce Architecture

### Custom Objects

- Medicine / Product
- Batch
- Chemist
- Sales Order
- Order Line
- Batch Allocation
- Return Claim

### Apex Components

- MediCoreFEFOAllocation
- MediCoreFEFOReallocation
- MediCoreBatchExpiryController
- MediCoreSalesOrderTrigger
- MediCoreSalesOrderLineTrigger

### Lightning Web Components

- mediCoreBatchExpiryTimeline

### Salesforce Flows

- Automatic Return Claim Creation
- Automatic Stock Reservation
- Expired Stock Identification
- Low Stock Alert
- Near Expiry Batch Alert
- Order Validation and Dispatch Control
- Product Recall Stock Control
- Purchase Receipt Stock Update
- Quality Inspection Stock Hold
- Shipment Status Management

## Project Structure

```text
MediCore-Pharma/
│
├── force-app/
│   └── main/
│       └── default/
│           ├── classes/
│           ├── triggers/
│           ├── flows/
│           ├── lwc/
│           ├── objects/
│           ├── reports/
│           └── dashboards/
│
├── manifest/
├── config/
├── scripts/
├── sfdx-project.json
├── package.json
└── README.md
```

## Business Benefits

1. Reduces medicine expiry-related inventory losses.
2. Improves stock allocation through FEFO logic.
3. Reduces manual inventory management.
4. Improves visibility into batch expiry and stock availability.
5. Streamlines return claim processing.
6. Supports better pharmaceutical distribution decisions.

## Development Environment

- Salesforce Developer Edition
- Visual Studio Code
- Salesforce Extension Pack
- Salesforce CLI
- Git and GitHub

## Project Objective

The primary objective of MediCore Pharma is to develop a reliable, automated, and scalable pharmaceutical distribution management system that improves inventory efficiency, minimizes expiry losses, and enhances operational transparency.

---

**Project Name:** MediCore Pharma

**Domain:** Pharmaceutical Distribution & Inventory Management

**Platform:** Salesforce

**Repository:** MediCore-Pharma