import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/bouncy_card.dart';
import '../widgets/shared.dart';

class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key, this.authClient});

  final SupabaseClient? authClient;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  @override
  Widget build(BuildContext context) {
    final client = widget.authClient;
    if (client == null) {
      return const PageFrame(
        title: 'Announcements',
        subtitle: 'Share updates and promotions with your customers.',
        child: _AnnouncementNotice(
          icon: Icons.cloud_off_outlined,
          message: 'Connect your database to publish announcements.',
        ),
      );
    }
    return PageFrame(
      title: 'Announcements',
      subtitle: 'Share promotions, product updates, and store news.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BouncyCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 540;
                  final intro = Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.campaign_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Reach every customer',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Published announcements appear as notifications in customer accounts.',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final button = AnnouncementCreateButton(authClient: client);
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [intro, const SizedBox(height: 14), button],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: intro),
                      const SizedBox(width: 18),
                      button,
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Published announcements',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: client.from('announcements').stream(primaryKey: ['id']),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  return Text(
                    '${snapshot.data!.length} total',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: client
                .from('announcements')
                .stream(primaryKey: ['id'])
                .order('published_at', ascending: false),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _AnnouncementNotice(
                  icon: Icons.error_outline_rounded,
                  message: 'Unable to load announcements: ${snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final announcements = snapshot.data!;
              if (announcements.isEmpty) {
                return const _AnnouncementNotice(
                  icon: Icons.campaign_outlined,
                  message:
                      'No announcements yet. Create one to share news or a promotion with customers.',
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: announcements.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) =>
                    _AnnouncementCard(announcement: announcements[index]),
              );
            },
          ),
        ],
      ),
    );
  }
}

class AnnouncementCreateButton extends StatefulWidget {
  const AnnouncementCreateButton({super.key, required this.authClient});

  final SupabaseClient authClient;

  @override
  State<AnnouncementCreateButton> createState() =>
      _AnnouncementCreateButtonState();
}

class _AnnouncementCreateButtonState extends State<AnnouncementCreateButton> {
  bool publishing = false;

  Future<void> _createAnnouncement() async {
    final draft = await showDialog<_AnnouncementDraft>(
      context: context,
      builder: (context) => const _AnnouncementComposer(),
    );
    if (draft == null || !mounted) return;

    setState(() => publishing = true);
    try {
      final result = await widget.authClient.rpc(
        'publish_announcement',
        params: {
          'p_title': draft.title,
          'p_message': draft.message,
          'p_type': draft.type,
        },
      );
      if (result is! num) {
        throw StateError('The publish operation returned an invalid result.');
      }
      final recipients = result.toInt();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              recipients == 0
                  ? 'Announcement published. No customer accounts were found.'
                  : 'Announcement sent to $recipients customer ${recipients == 1 ? 'account' : 'accounts'}.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Unable to publish announcement: $error')),
        );
    } finally {
      if (mounted) setState(() => publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: publishing ? null : _createAnnouncement,
    icon: publishing
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.add_rounded),
    label: const Text('Create announcement'),
  );
}

class _AnnouncementDraft {
  const _AnnouncementDraft({
    required this.title,
    required this.message,
    required this.type,
  });

  final String title;
  final String message;
  final String type;
}

class _AnnouncementComposer extends StatefulWidget {
  const _AnnouncementComposer();

  @override
  State<_AnnouncementComposer> createState() => _AnnouncementComposerState();
}

class _AnnouncementComposerState extends State<_AnnouncementComposer> {
  final formKey = GlobalKey<FormState>();
  final titleController = TextEditingController();
  final messageController = TextEditingController();
  String type = 'general';

  @override
  void dispose() {
    titleController.dispose();
    messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Create announcement'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(
                  labelText: 'Announcement type',
                  prefixIcon: Icon(Icons.label_outline_rounded),
                ),
                items: const [
                  DropdownMenuItem(value: 'general', child: Text('General')),
                  DropdownMenuItem(value: 'sale', child: Text('Sale')),
                  DropdownMenuItem(
                    value: 'product_update',
                    child: Text('New product'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => type = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: titleController,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. Weekend appliance sale',
                  prefixIcon: Icon(Icons.title_rounded),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter an announcement title.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: messageController,
                minLines: 4,
                maxLines: 6,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  hintText: 'Write the details customers should know.',
                  alignLabelWithHint: true,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter an announcement message.'
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                'This announcement will be sent to all customer accounts.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton.icon(
        onPressed: () {
          if (!formKey.currentState!.validate()) return;
          Navigator.pop(
            context,
            _AnnouncementDraft(
              title: titleController.text.trim(),
              message: messageController.text.trim(),
              type: type,
            ),
          );
        },
        icon: const Icon(Icons.send_rounded, size: 17),
        label: const Text('Publish'),
      ),
    ],
  );
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement});

  final Map<String, dynamic> announcement;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final type = (announcement['type'] ?? 'general').toString();
    final date = DateTime.tryParse(
      (announcement['published_at'] ?? '').toString(),
    )?.toLocal();
    final dateText = date == null
        ? 'Recently published'
        : MaterialLocalizations.of(context).formatMediumDate(date);
    final (icon, label) = switch (type) {
      'sale' => (Icons.local_offer_outlined, 'Sale'),
      'product_update' => (Icons.new_releases_outlined, 'New product'),
      _ => (Icons.campaign_outlined, 'General'),
    };
    return BouncyCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        (announcement['title'] ?? 'Announcement').toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: colors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    (announcement['message'] ?? '').toString(),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sent to all customers · $dateText',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementNotice extends StatelessWidget {
  const _AnnouncementNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
