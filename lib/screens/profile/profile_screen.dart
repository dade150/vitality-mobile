import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../models/profile.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_date_picker.dart';
import '../../utils/app_feedback.dart';
import '../../utils/clinical_bounds.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/section_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  /// Accetta sia la virgola sia il punto (tastiera italiana).
  static double? _parseDouble(String raw) => ClinicalBounds.parseDouble(raw);

  Future<void> _editProfile(BuildContext context, ProfileProvider profileProvider) async {
    final profile = profileProvider.profile;
    if (profile == null) return;

    final nameController = TextEditingController(text: profile.name);
    final surnameController = TextEditingController(text: profile.surname);
    final phoneController = TextEditingController(text: profile.phone);
    final weightController = TextEditingController(text: profile.peso.toStringAsFixed(1));
    final heightController = TextEditingController(text: profile.altezza.toString());

    // Nullable: se manca la data, il campo resta vuoto finché non la scegli.
    DateTime? selectedBirth = profile.birth;
    String gender = profile.sesso;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            ),
            child: StatefulBuilder(
              builder: (context, setState) {
                final genderItems = [
                  for (final v in Profile.sessoValues)
                    DropdownMenuItem(value: v, child: Text(Profile.labelForSesso(v))),
                  // Valore già nel DB ma non proposto dall'app: va mostrato
                  // altrimenti DropdownButton va in assert.
                  if (gender.isNotEmpty && !Profile.sessoValues.contains(gender))
                    DropdownMenuItem(value: gender, child: Text(Profile.labelForSesso(gender))),
                ];

                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Modifica dati', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(labelText: 'Nome'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: surnameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(labelText: 'Cognome'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: phoneController,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Telefono'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: AppPickerTile(
                              icon: Icons.calendar_month_outlined,
                              caption: 'Data di nascita',
                              valueText: selectedBirth == null
                                  ? 'gg/mm/aaaa'
                                  : DateFormat('dd/MM/yyyy').format(selectedBirth!),
                              onTap: () async {
                                final now = DateTime.now();
                                final first = DateTime(now.year - 120);
                                var initial = selectedBirth ?? DateTime(now.year - 60);
                                final picked = await AppDateTimePicker.pickDate(
                                  context: context,
                                  initialDate: initial,
                                  firstDate: first,
                                  lastDate: now,
                                  helpText: 'Data di nascita',
                                );
                                if (picked != null) {
                                  setState(() => selectedBirth = picked);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: gender.isEmpty ? null : gender,
                              decoration: const InputDecoration(labelText: 'Sesso'),
                              items: genderItems,
                              onChanged: (v) => setState(() => gender = v ?? gender),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: weightController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(labelText: 'Peso (kg)'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: heightController,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(labelText: 'Altezza (cm)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                          onPressed: () async {
                            final parsedWeight = _parseDouble(weightController.text);
                            final weightErr = ClinicalBounds.validateWeight(parsedWeight);
                            if (weightErr != null) {
                              AppFeedback.showErrorDialog(sheetContext, message: weightErr);
                              return;
                            }
                            final parsedHeight = int.tryParse(heightController.text.trim());
                            final heightErr = ClinicalBounds.validateHeight(parsedHeight);
                            if (heightErr != null) {
                              AppFeedback.showErrorDialog(sheetContext, message: heightErr);
                              return;
                            }
                            final ok = await profileProvider.updateProfile(
                              name: nameController.text,
                              surname: surnameController.text,
                              phone: phoneController.text,
                              birth: selectedBirth,
                              sesso: gender.isEmpty ? null : gender,
                              peso: parsedWeight!,
                              altezza: parsedHeight!,
                            );
                            if (!sheetContext.mounted) return;
                            if (!ok) {
                              // Errore atteso: resta nel form con il motivo.
                              AppFeedback.showErrorDialog(
                                sheetContext,
                                message: profileProvider.errorMessage ??
                                    'Salvataggio non riuscito. Riprova.',
                              );
                              return;
                            }
                            Navigator.of(sheetContext).pop();
                          },
                          child: const Text('Salva'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      );
    } finally {
      nameController.dispose();
      surnameController.dispose();
      phoneController.dispose();
      weightController.dispose();
      heightController.dispose();
    }
  }

  Future<void> _editVitalParams(BuildContext context, ProfileProvider profileProvider) async {
    final profile = profileProvider.profile;
    if (profile == null) return;

    final formKey = GlobalKey<FormState>();
    final weightController = TextEditingController(
      text: profile.peso > 0 ? profile.peso.toStringAsFixed(1) : '',
    );
    final heightController = TextEditingController(
      text: profile.altezza > 0 ? profile.altezza.toString() : '',
    );

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Modifica parametri vitali',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: weightController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(labelText: 'Peso (kg)'),
                            validator: (v) => ClinicalBounds.validateWeight(_parseDouble(v ?? '')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: heightController,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(labelText: 'Altezza (cm)'),
                            validator: (v) => ClinicalBounds.validateHeight(int.tryParse((v ?? '').trim())),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                        onPressed: () async {
                          if (!(formKey.currentState?.validate() ?? false)) return;
                          final ok = await profileProvider.updateProfile(
                            peso: _parseDouble(weightController.text)!,
                            altezza: int.parse(heightController.text.trim()),
                          );
                          if (!sheetContext.mounted) return;
                          if (!ok) {
                            AppFeedback.showErrorDialog(
                              sheetContext,
                              message: profileProvider.errorMessage ??
                                  'Salvataggio non riuscito. Riprova.',
                            );
                            return;
                          }
                          Navigator.of(sheetContext).pop();
                        },
                        child: const Text('Salva'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      weightController.dispose();
      heightController.dispose();
    }
  }

  Future<void> _editAnamnesis(BuildContext context, ProfileProvider profileProvider) async {
    final profile = profileProvider.profile;
    if (profile == null) return;

    final noteController = TextEditingController(text: profile.noteAnamnestiche ?? '');

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Modifica note anamnestiche',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    'Queste informazioni aiutano l\'assistente a contestualizzare sempre le risposte (es. altre patologie, allergie, intolleranze).',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteController,
                    maxLines: 5,
                    maxLength: 400,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      labelText: 'Altre patologie o note utili',
                      hintText: 'Es. ipertensione, celiachia, allergie...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      onPressed: () async {
                        final ok = await profileProvider.updateProfile(
                          noteAnamnestiche: noteController.text.trim(),
                        );
                        if (!sheetContext.mounted) return;
                        if (!ok) {
                          AppFeedback.showErrorDialog(
                            sheetContext,
                            message: profileProvider.errorMessage ??
                                'Salvataggio non riuscito. Riprova.',
                          );
                          return;
                        }
                        Navigator.of(sheetContext).pop();
                      },
                      child: const Text('Salva'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } finally {
      noteController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final profileProvider = context.watch<ProfileProvider>();
    final profile = profileProvider.profile;
    final noteText = profile?.noteAnamnestiche?.trim() ?? '';
    final hasNote = noteText.isNotEmpty;

    if (profile == null) {
      return AppScaffold(
        navIndex: 0,
        body: Center(
          child: profileProvider.loadFailed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 48, color: cs.error),
                    const SizedBox(height: 12),
                    const Text('Impossibile caricare il profilo.'),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: profileProvider.refresh,
                      child: const Text('Riprova'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    }

    return AppScaffold(
      navIndex: 0,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Torna alla chat',
              ),
              Text('Profilo', style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          SectionCard(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: cs.primaryContainer,
                  child: Icon(Icons.person_rounded, size: 48, color: cs.primary),
                ),
                const SizedBox(height: 16),
                Text('${profile.name} ${profile.surname}', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  '${profile.email}\n${profile.phone}\n'
                  'Età: ${profile.age ?? '—'} anni\n'
                  'Sesso: ${profile.sessoLabel}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                PillButton(
                  label: 'Modifica dati',
                  icon: Icons.edit_rounded,
                  filled: true,
                  onTap: () => _editProfile(context, profileProvider),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _SectionHeaderWithEdit(
            title: 'Parametri vitali',
            onEdit: () => _editVitalParams(context, profileProvider),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 520 ? 3 : 1;
              final items = [
                _VitalStat(
                  icon: Icons.monitor_weight_outlined,
                  label: 'Peso',
                  value: profile.peso.toStringAsFixed(1),
                  unit: 'kg',
                  color: cs.primary,
                ),
                _VitalStat(
                  icon: Icons.height_rounded,
                  label: 'Altezza',
                  value: profile.altezza.toString(),
                  unit: 'cm',
                  color: cs.secondary,
                ),
                _VitalStat(
                  icon: Icons.speed_rounded,
                  label: 'BMI',
                  value: profile.bmi > 0 ? profile.bmi.toStringAsFixed(1) : '—',
                  unit: profile.bmi > 0 ? 'kg/m²' : '',
                  color: cs.tertiary,
                ),
              ];
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: columns == 1 ? 3.4 : 1.15,
                children: items,
              );
            },
          ),
          const SizedBox(height: 24),
          _SectionHeaderWithEdit(
            title: 'Note anamnestiche',
            onEdit: () => _editAnamnesis(context, profileProvider),
          ),
          const SizedBox(height: 12),
          SectionCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: cs.primary.withValues(alpha: 0.15),
                  child: Icon(Icons.medical_information_outlined, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Altre patologie e informazioni utili',
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasNote
                            ? noteText
                            : 'Nessuna nota inserita. Premi Modifica per aggiungere altre patologie, allergie o dettagli utili per il tuo assistente.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hasNote ? cs.onSurface : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                final auth = context.read<AuthProvider>();
                await auth.signOut();
                if (!context.mounted) return;
                Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
              },
              icon: Icon(Icons.logout_rounded, color: cs.error),
              label: Text('Esci', style: TextStyle(color: cs.error)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeaderWithEdit extends StatelessWidget {
  final String title;
  final VoidCallback onEdit;

  const _SectionHeaderWithEdit({
    required this.title,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentText = isDark ? cs.primary : AppColors.accentText;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(title, style: theme.textTheme.titleLarge),
        ),
        const SizedBox(width: 8),
        Material(
          color: cs.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: accentText.withValues(alpha: 0.55),
              width: 1.3,
            ),
          ),
          child: InkWell(
            onTap: onEdit,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: accentText,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Modifica',
                    style: TextStyle(
                      color: accentText,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VitalStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final Color color;

  const _VitalStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          CircleAvatar(radius: 20, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: theme.textTheme.bodyMedium),
                Text.rich(
                  TextSpan(
                    text: value,
                    style: theme.textTheme.headlineSmall,
                    children: [
                      TextSpan(text: ' $unit', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}