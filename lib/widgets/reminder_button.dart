import 'package:flutter/material.dart';
import 'package:reus_tarragona_bus/l10n/app_localizations.dart';
import '../services/reminder_service.dart';

/// Campanella sulla corsa: imposta (o spegne) il promemoria "il tuo bus parte tra x minuti".
class ReminderButton extends StatefulWidget {
  final DateTime departure; // ora locale di Tarragona
  final String originId, destinationId;
  final Color color;
  const ReminderButton({
    super.key,
    required this.departure,
    required this.originId,
    required this.destinationId,
    required this.color,
  });

  @override
  State<ReminderButton> createState() => _ReminderButtonState();
}

class _ReminderButtonState extends State<ReminderButton> {
  static const presets = [5, 10, 15, 30, 60];
  bool _on = false;

  int get _id => ReminderService.idFor(widget.departure, widget.originId, widget.destinationId);

  @override
  void initState() {
    super.initState();
    ReminderService.instance.isActive(_id).then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<int?> _askCustom() {
    final l = AppLocalizations.of(context)!;
    final ctrl = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.reminderCustomTitle),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'min'),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)),
              child: Text(MaterialLocalizations.of(ctx).okButtonLabel)),
        ],
      ),
    );
  }

  Future<void> _tap() async {
    final l = AppLocalizations.of(context)!;
    final msg = ScaffoldMessenger.of(context);
    // -1 = spegni, 0 = personalizzato, altrimenti i minuti scelti
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.reminderSheetTitle, style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in presets)
                  ActionChip(label: Text(l.minutesAbbrev(m)), onPressed: () => Navigator.pop(ctx, m)),
                ActionChip(label: Text(l.reminderCustom), onPressed: () => Navigator.pop(ctx, 0)),
              ]),
              if (_on)
                TextButton.icon(
                    onPressed: () => Navigator.pop(ctx, -1),
                    icon: const Icon(Icons.notifications_off_outlined),
                    label: Text(l.reminderOff)),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == -1) {
      await ReminderService.instance.cancel(_id);
      if (mounted) setState(() => _on = false);
      return;
    }
    final minutes = choice == 0 ? await _askCustom() : choice;
    if (minutes == null || minutes < 1 || !mounted) return;
    final d = widget.departure;
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final res = await ReminderService.instance.set(
      id: _id,
      departure: d,
      minutesBefore: minutes,
      title: l.appTitle,
      body: l.reminderBody(minutes),
      channelName: l.reminderChannel,
    );
    if (!mounted) return;
    setState(() => _on = res == ReminderResult.ok);
    msg.showSnackBar(SnackBar(
        content: Text(switch (res) {
      ReminderResult.ok => l.reminderOn(minutes, time),
      ReminderResult.denied => l.reminderDenied,
      ReminderResult.tooLate => l.reminderTooLate,
      ReminderResult.error => l.reminderError,
    })));
  }

  @override
  Widget build(BuildContext context) => IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        tooltip: AppLocalizations.of(context)!.reminderTip,
        icon: Icon(_on ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
            color: widget.color, size: 22),
        onPressed: _tap,
      );
}
