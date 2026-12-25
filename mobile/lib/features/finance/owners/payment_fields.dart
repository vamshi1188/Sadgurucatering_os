import 'package:flutter/material.dart';

import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import 'ledger.dart';

/// Shared civil date, method, and optional reference fields.
class PaymentFields extends StatelessWidget {
  const PaymentFields({
    super.key,
    required this.date,
    required this.onDate,
    required this.method,
    required this.onMethod,
    required this.reference,
    required this.enabled,
    this.expense = false,
    this.earliest,
  });
  final DateTime date;
  final DateTime? earliest;
  final ValueChanged<DateTime> onDate;
  final String method;
  final ValueChanged<String> onMethod;
  final TextEditingController reference;
  final bool enabled, expense;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: enabled
              ? () async {
                  final selected = await showDatePicker(
                    context: context,
                    firstDate: earliest ?? DateTime(1900),
                    lastDate: indiaToday(),
                    initialDate: date,
                  );
                  if (selected != null && context.mounted) onDate(selected);
                }
              : null,
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(
            '${expense ? l.ownerDate : l.workDate} · ${dayKey(date)}',
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: method,
          isExpanded: true,
          decoration: InputDecoration(labelText: l.workMethod),
          items: [
            for (final e in paymentLabels(l).entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: enabled
              ? (value) {
                  if (value != null) onMethod(value);
                }
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: reference,
          enabled: enabled,
          decoration: InputDecoration(labelText: l.workOptionalRef),
          validator: (s) =>
              (s ?? '').runes.length > 150 ? l.validationError : null,
        ),
      ],
    );
  }
}

class PayerPicker extends StatelessWidget {
  const PayerPicker({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return FormField<String>(
      initialValue: value,
      validator: (_) => value == null ? l.ownerSelectPayer : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.paymentPayer),
          Wrap(
            spacing: 12,
            children: [
              for (final code in ['me', 'dad'])
                ChoiceChip(
                  label: Text(ownerName(l, code)),
                  selected: value == code,
                  onSelected: onChanged == null
                      ? null
                      : (_) {
                          field.didChange(code);
                          onChanged!(code);
                        },
                ),
            ],
          ),
          if (field.errorText case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}
