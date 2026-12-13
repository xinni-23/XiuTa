import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_colors.dart';

class ReportFeedback extends StatefulWidget {
  const ReportFeedback({
    super.key,
    required this.client,
    required this.reportId,
    this.readOnly = false,
  });

  final SupabaseClient client;
  final String reportId;
  final bool readOnly;

  @override
  State<ReportFeedback> createState() => _ReportFeedbackState();
}

class _ReportFeedbackState extends State<ReportFeedback> {
  final _comment = TextEditingController();
  late Future<Map<String, dynamic>?> _feedback = _load();
  int _rating = 0;
  bool _saving = false;
  String? _error;

  Future<Map<String, dynamic>?> _load() => widget.client
      .from('report_feedback')
      .select('rating, comment')
      .eq('report_id', widget.reportId)
      .maybeSingle()
      .timeout(const Duration(seconds: 10));

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || widget.readOnly || _rating == 0) return;
    final comment = _comment.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.client
          .from('report_feedback')
          .insert({
            'report_id': widget.reportId,
            'rating': _rating,
            'comment': comment.isEmpty ? null : comment,
          })
          .select('rating, comment')
          .single()
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() => _feedback = Future.value(saved));
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == '23505') {
          _feedback = _load();
        } else {
          _error = error.code == '42501'
              ? 'Feedback is available only for your completed reports.'
              : 'Could not submit feedback. Try again.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not confirm submission. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: XiuTaColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.readOnly ? 'User feedback' : 'Report feedback',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          FutureBuilder<Map<String, dynamic>?>(
            future: _feedback,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Could not load feedback.'),
                    TextButton(
                      onPressed: () => setState(() => _feedback = _load()),
                      child: const Text('Try again'),
                    ),
                  ],
                );
              }
              final feedback = snapshot.data;
              if (feedback != null) {
                final rating = feedback['rating'] as int;
                final comment = feedback['comment'] as String?;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.star, color: XiuTaColors.pending),
                        const SizedBox(width: 6),
                        Text('$rating out of 5 stars'),
                      ],
                    ),
                    if (comment != null && comment.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(comment),
                    ],
                  ],
                );
              }
              if (widget.readOnly) return const Text('No feedback submitted.');
              return _form();
            },
          ),
        ],
      ),
    ),
  );

  Widget _form() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Star rating (required)'),
      Wrap(
        children: [
          for (var star = 1; star <= 5; star++)
            IconButton(
              tooltip: 'Rate $star out of 5 stars',
              onPressed: _saving ? null : () => setState(() => _rating = star),
              color: XiuTaColors.primaryStrong,
              isSelected: star <= _rating,
              icon: const Icon(Icons.star_border),
              selectedIcon: const Icon(Icons.star),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _comment,
        enabled: !_saving,
        minLines: 3,
        maxLines: 5,
        maxLength: 1000,
        decoration: const InputDecoration(
          labelText: 'Comment (optional)',
          alignLabelWithHint: true,
          border: OutlineInputBorder(),
        ),
      ),
      if (_error != null)
        Text(_error!, style: const TextStyle(color: XiuTaColors.rejected)),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _saving || _rating == 0 ? null : _submit,
        child: Text(_saving ? 'Submitting…' : 'Submit feedback'),
      ),
    ],
  );
}
