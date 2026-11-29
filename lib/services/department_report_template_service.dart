// lib/services/department_report_template_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/department_report_template_model.dart';

class DepartmentReportTemplateService {
  static final DepartmentReportTemplateService instance =
      DepartmentReportTemplateService._internal();
  factory DepartmentReportTemplateService() => instance;
  DepartmentReportTemplateService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collection = 'department_report_templates';

  Stream<List<DepartmentReportTemplate>> streamAllTemplates() {
    return _firestore
        .collection(_collection)
        .orderBy('order')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => DepartmentReportTemplate.fromMap(d.data(), d.id))
            .toList());
  }

  Stream<List<DepartmentReportTemplate>> streamActiveTemplates() {
    return _firestore
        .collection(_collection)
        .where('isActive', isEqualTo: true)
        .orderBy('order')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => DepartmentReportTemplate.fromMap(d.data(), d.id))
            .toList());
  }

  Future<String> addTemplate(DepartmentReportTemplate template) async {
    final docRef = await _firestore.collection(_collection).add(template.toMap());
    return docRef.id;
  }

  Future<void> updateTemplate(DepartmentReportTemplate template) async {
    await _firestore.collection(_collection).doc(template.id).update({
      'key': template.key,
      'name': template.name,
      'description': template.description,
      'isActive': template.isActive,
      'order': template.order,
      'steps': template.steps.map((s) => s.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
      'missionId': template.missionId,
    });
  }

  Future<void> deleteTemplate(String templateId) async {
    await _firestore.collection(_collection).doc(templateId).delete();
  }

  /// Bootstrap: creates any of the four default department templates
  /// (Kanak-Kanak, Penatalayanan, SSPM, Wanita — per `lib/Central Data.md`)
  /// that don't already exist yet, keyed by `key` rather than "collection
  /// empty" — safe to call repeatedly, and backfills newly-added defaults
  /// (e.g. SSPM/Wanita) for a project that already seeded the first two.
  Future<void> seedDefaultTemplatesIfEmpty({required String createdBy}) async {
    final existing = await _firestore.collection(_collection).get();
    final existingKeys = existing.docs.map((d) => d.data()['key'] as String?).toSet();

    final defaults = _defaultTemplates(createdBy);
    final batch = _firestore.batch();
    var anyAdded = false;
    for (final template in defaults) {
      if (existingKeys.contains(template.key)) continue;
      batch.set(_firestore.collection(_collection).doc(), template.toMap());
      anyAdded = true;
    }
    if (anyAdded) await batch.commit();
  }

  List<DepartmentReportTemplate> _defaultTemplates(String createdBy) {
    final kanakKanak = DepartmentReportTemplate(
      id: '',
      key: 'kanak_kanak',
      name: "Kanak-Kanak (Children's Ministry)",
      isActive: true,
      order: 0,
      createdBy: createdBy,
      steps: [
        TemplateStep(
          id: 'demographics',
          title: 'Demographics (ages under 15)',
          fields: [
            TemplateField(id: 'count0to2', label: 'Bayi (0-2 years)', type: FieldType.number),
            TemplateField(id: 'count3to5', label: 'Tadika (3-5 years)', type: FieldType.number),
            TemplateField(id: 'count6to9', label: 'Kanak-Kanak (6-9 years)', type: FieldType.number),
            TemplateField(id: 'count10to12', label: 'Remaja (10-12 years)', type: FieldType.number),
            TemplateField(id: 'count13to14', label: 'Pra-Belia (13-14 years)', type: FieldType.number),
          ],
        ),
        TemplateStep(
          id: 'apta',
          title: 'APTA',
          fields: [
            TemplateField(id: 'aptaSdaFamilies', label: 'SDA Families', type: FieldType.number),
            TemplateField(id: 'aptaNonSdaFamilies', label: 'Non-SDA Families', type: FieldType.number),
          ],
        ),
        TemplateStep(
          id: 'discipleship',
          title: 'Discipleship',
          fields: [
            TemplateField(
                id: 'kidEnrollment',
                label: 'Kids in Discipleship (KID) Enrollment',
                type: FieldType.number),
            TemplateField(
                id: 'familiesWithRegularWorship',
                label: 'Families with Regular Family Worship',
                type: FieldType.number),
          ],
        ),
      ],
    );

    final penatalayanan = DepartmentReportTemplate(
      id: '',
      key: 'penatalayanan',
      name: 'Penatalayanan (Stewardship)',
      isActive: true,
      order: 1,
      createdBy: createdBy,
      steps: [
        TemplateStep(
          id: 'tithe_offerings',
          title: 'Borang AP - Tithe & Offerings',
          fields: [
            TemplateField(
              id: 'months',
              label: 'Monthly Tithe & Offerings',
              type: FieldType.repeatingGroup,
              repeatCount: 3,
              repeatLabels: const ['Month 1', 'Month 2', 'Month 3'],
              subFields: [
                TemplateField(
                    id: 'titheAmount', label: 'Tithe', type: FieldType.currency, prefix: 'RM'),
                TemplateField(id: 'titheGivers', label: 'Tithe Givers', type: FieldType.number),
                TemplateField(
                    id: 'offeringAmount', label: 'Offering', type: FieldType.currency, prefix: 'RM'),
                TemplateField(
                    id: 'systematicGivers', label: 'Systematic Givers', type: FieldType.number),
              ],
            ),
          ],
        ),
        TemplateStep(
          id: 'employment',
          title: 'Borang BP - Employment Breakdown',
          fields: [
            TemplateField(
                id: 'employedPermanent',
                label: 'Pekerjaan Tetap (Permanent)',
                type: FieldType.number),
            TemplateField(
                id: 'selfEmployed', label: 'Bekerja Sendiri (Self-Employed)', type: FieldType.number),
            TemplateField(
                id: 'unemployed',
                label: 'Belum Mempunyai Pekerjaan (Unemployed)',
                type: FieldType.number),
          ],
        ),
        TemplateStep(
          id: 'activities',
          title: 'Borang BP - Activities',
          fields: [
            TemplateField(id: 'sermonsDelivered', label: 'Sermons Delivered', type: FieldType.number),
            TemplateField(id: 'seminarsHosted', label: 'Seminars Hosted', type: FieldType.number),
            TemplateField(
                id: 'familyVisitations', label: 'Family Visitations', type: FieldType.number),
          ],
        ),
      ],
    );

    // Jabatan SSPM (Sabbath School) — Borang A & B, per Central Data.md §5.
    final sspm = DepartmentReportTemplate(
      id: '',
      key: 'sspm',
      name: 'Jabatan SSPM (Sabbath School)',
      isActive: true,
      order: 2,
      createdBy: createdBy,
      steps: [
        TemplateStep(
          id: 'demographics',
          title: 'Demographics',
          fields: [
            TemplateField(id: 'count0to2', label: 'Bayi (0-2 years)', type: FieldType.number),
            TemplateField(id: 'count3to5', label: 'Tadika (3-5 years)', type: FieldType.number),
            TemplateField(id: 'count6to9', label: 'Kanak-Kanak (6-9 years)', type: FieldType.number),
            TemplateField(id: 'count10to12', label: 'Remaja (10-12 years)', type: FieldType.number),
            TemplateField(id: 'count13to14', label: 'Pra-Belia (13-14 years)', type: FieldType.number),
            TemplateField(id: 'countBelia15to18', label: 'Belia (15-18 years)', type: FieldType.number),
            TemplateField(
                id: 'countDewasaMuda19to35', label: 'Dewasa Muda (19-35 years)', type: FieldType.number),
            TemplateField(id: 'countDewasa36plus', label: 'Dewasa (36+ years)', type: FieldType.number),
          ],
        ),
        TemplateStep(
          id: 'sabbath_school_stats',
          title: 'Sabbath School Statistics',
          fields: [
            TemplateField(
                id: 'activeMembers',
                label: 'Total Active Sabbath School Members',
                type: FieldType.number),
            TemplateField(
                id: 'activeSmallGroups',
                label: 'Total Active Small Groups (Kelompok Kecil)',
                type: FieldType.number),
            TemplateField(
                id: 'reclaimedMembers',
                label: 'Reclaimed Church Members (Anggota yang dimenangi semula)',
                type: FieldType.number),
          ],
        ),
      ],
    );

    // Pelayanan Wanita — Borang Suku Tahun, per Central Data.md §4.
    final wanita = DepartmentReportTemplate(
      id: '',
      key: 'wanita',
      name: 'Pelayanan Wanita (Women\'s Ministry)',
      isActive: true,
      order: 3,
      createdBy: createdBy,
      steps: [
        TemplateStep(
          id: 'strategic_pillars',
          title: 'Strategic Pillar Activities',
          subtitle: 'Number of activities held under each pillar this quarter',
          fields: [
            TemplateField(id: 'leadershipTraining', label: 'Leadership Training', type: FieldType.number),
            TemplateField(id: 'literacyInitiatives', label: 'Literacy Initiatives', type: FieldType.number),
            TemplateField(
                id: 'povertyAlleviation', label: 'Poverty Alleviation', type: FieldType.number),
            TemplateField(
                id: 'healthRiskAwareness', label: 'Health Risk Awareness', type: FieldType.number),
            TemplateField(
                id: 'workloadManagement', label: 'Workload Management', type: FieldType.number),
            TemplateField(
                id: 'abuseEnditnow',
                label: 'Abuse Awareness (EnditNow Campaign)',
                type: FieldType.number),
          ],
        ),
        TemplateStep(
          id: 'special_events',
          title: 'Special Events',
          fields: [
            TemplateField(
                id: 'worldDayOfPrayer',
                label: "Women's World Day of Prayer observed",
                type: FieldType.checkbox,
                required: false),
            TemplateField(
                id: 'ministriesEmphasisDay',
                label: "Women's Ministries Emphasis Day observed",
                type: FieldType.checkbox,
                required: false),
          ],
        ),
        TemplateStep(
          id: 'welfare',
          title: 'Welfare Statistics',
          fields: [
            TemplateField(
                id: 'medicalHospitalVisits', label: 'Medical / Hospital Visits', type: FieldType.number),
            TemplateField(
                id: 'communityCleaning', label: 'Community Cleaning Activities', type: FieldType.number),
            TemplateField(id: 'aidDonations', label: 'Aid Donations Given', type: FieldType.number),
          ],
        ),
      ],
    );

    return [kanakKanak, penatalayanan, sspm, wanita];
  }
}
