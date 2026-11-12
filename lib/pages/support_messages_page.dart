import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/shared.dart';

enum _SupportMessageFilter { all, unreplied, unread }

class SupportMessagesPage extends StatefulWidget {
  const SupportMessagesPage({super.key, this.authClient});

  final SupabaseClient? authClient;

  @override
  State<SupportMessagesPage> createState() => _SupportMessagesPageState();
}

class _SupportMessagesPageState extends State<SupportMessagesPage> {
  String? selectedUserId;
  String searchQuery = '';
  _SupportMessageFilter _messageFilter = _SupportMessageFilter.all;

  @override
  Widget build(BuildContext context) {
    final client = widget.authClient;
    if (client == null) {
      return const PageFrame(
        title: 'Customer messages',
        subtitle: 'Read support conversations from your customers.',
        child: _MessagesNotice(
          icon: Icons.cloud_off_outlined,
          message: 'Connect your database to view customer messages.',
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, pageConstraints) => Padding(
        padding: EdgeInsets.all(pageConstraints.maxWidth < 600 ? 16 : 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.forum_outlined,
                                color: Theme.of(context).colorScheme.primary,
                                size: 24,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Customer messages',
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'View and reply to customer inquiries and support messages.',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: client
                        .from('support_messages')
                        .stream(primaryKey: ['id'])
                        .order('created_at'),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _MessagesNotice(
                          icon: Icons.error_outline,
                          message:
                              'Unable to load support messages: ${snapshot.error}',
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      late final Map<String, List<_SupportMessage>>
                      conversations;
                      try {
                        conversations = _groupConversations(snapshot.data!);
                      } on FormatException catch (error) {
                        return _MessagesNotice(
                          icon: Icons.warning_amber_rounded,
                          message:
                              'A support message could not be displayed: ${error.message}',
                        );
                      }
                      final query = searchQuery.trim().toLowerCase();
                      final allConversations = conversations.values.toList();
                      final unrepliedCount = allConversations
                          .where(_isUnrepliedConversation)
                          .length;
                      final unreadCount = allConversations
                          .where(_hasUnreadCustomerMessages)
                          .length;
                      final filtered =
                          allConversations.where((messages) {
                            final matchesFilter = switch (_messageFilter) {
                              _SupportMessageFilter.all => true,
                              _SupportMessageFilter.unreplied =>
                                _isUnrepliedConversation(messages),
                              _SupportMessageFilter.unread =>
                                _hasUnreadCustomerMessages(messages),
                            };
                            final matchesQuery =
                                query.isEmpty ||
                                _customerLabel(
                                  messages.first.userId,
                                ).toLowerCase().contains(query) ||
                                messages.first.userId.toLowerCase().contains(
                                  query,
                                ) ||
                                messages.last.body.toLowerCase().contains(
                                  query,
                                );
                            return matchesFilter && matchesQuery;
                          }).toList()..sort(
                            (a, b) =>
                                b.last.createdAt.compareTo(a.last.createdAt),
                          );
                      final selectedMatches = selectedUserId == null
                          ? <List<_SupportMessage>>[]
                          : filtered
                                .where(
                                  (messages) =>
                                      messages.first.userId == selectedUserId,
                                )
                                .toList();
                      final activeUserId = selectedMatches.isNotEmpty
                          ? selectedMatches.first.first.userId
                          : filtered.isEmpty
                          ? null
                          : filtered.first.first.userId;
                      final activeMatches = activeUserId == null
                          ? <List<_SupportMessage>>[]
                          : filtered
                                .where(
                                  (messages) =>
                                      messages.first.userId == activeUserId,
                                )
                                .toList();
                      final selectedMessages = activeMatches.isEmpty
                          ? null
                          : activeMatches.first;
                      final emptyMessage = query.isNotEmpty
                          ? 'No conversations match your search.'
                          : switch (_messageFilter) {
                              _SupportMessageFilter.all =>
                                'No customer conversations yet.',
                              _SupportMessageFilter.unreplied =>
                                'No conversations are waiting for a reply.',
                              _SupportMessageFilter.unread =>
                                'No unread customer messages.',
                            };
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                if (constraints.maxWidth < 760) {
                                  return _ConversationList(
                                    conversations: filtered,
                                    selectedUserId: activeUserId,
                                    searchQuery: searchQuery,
                                    selectedFilter: _messageFilter,
                                    totalCount: allConversations.length,
                                    unrepliedCount: unrepliedCount,
                                    unreadCount: unreadCount,
                                    emptyMessage: emptyMessage,
                                    onSearchChanged: (value) =>
                                        setState(() => searchQuery = value),
                                    onFilterChanged: (filter) =>
                                        setState(() => _messageFilter = filter),
                                    onSelected: (messages) =>
                                        _openConversation(client, messages),
                                  );
                                }
                                return Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SizedBox(
                                      width: constraints.maxWidth >= 1200
                                          ? 340
                                          : 310,
                                      child: _ConversationList(
                                        conversations: filtered,
                                        selectedUserId: activeUserId,
                                        searchQuery: searchQuery,
                                        selectedFilter: _messageFilter,
                                        totalCount: allConversations.length,
                                        unrepliedCount: unrepliedCount,
                                        unreadCount: unreadCount,
                                        emptyMessage: emptyMessage,
                                        onSearchChanged: (value) =>
                                            setState(() => searchQuery = value),
                                        onFilterChanged: (filter) => setState(
                                          () => _messageFilter = filter,
                                        ),
                                        onSelected: (messages) {
                                          setState(
                                            () => selectedUserId =
                                                messages.first.userId,
                                          );
                                          _markCustomerMessagesRead(
                                            client,
                                            messages.first.userId,
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: selectedMessages == null
                                          ? _MessagesNotice(
                                              icon: Icons.forum_outlined,
                                              message: filtered.isEmpty
                                                  ? emptyMessage
                                                  : 'Choose a conversation to read and reply.',
                                            )
                                          : _ConversationDetail(
                                              messages: selectedMessages,
                                              client: client,
                                              onRefreshRead: () =>
                                                  _markCustomerMessagesRead(
                                                    client,
                                                    selectedMessages
                                                        .first
                                                        .userId,
                                                  ),
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, List<_SupportMessage>> _groupConversations(
    List<Map<String, dynamic>> rows,
  ) {
    final grouped = <String, List<_SupportMessage>>{};
    for (final row in rows) {
      final message = _SupportMessage.fromMap(row);
      grouped.putIfAbsent(message.userId, () => []).add(message);
    }
    for (final messages in grouped.values) {
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    return grouped;
  }

  void _openConversation(
    SupabaseClient client,
    List<_SupportMessage> messages,
  ) {
    setState(() => selectedUserId = messages.first.userId);
    _markCustomerMessagesRead(client, messages.first.userId);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _ConversationScreen(
          messages: messages,
          client: client,
          stream: client
              .from('support_messages')
              .stream(primaryKey: ['id'])
              .eq('user_id', messages.first.userId)
              .order('created_at'),
          onRefreshRead: () =>
              _markCustomerMessagesRead(client, messages.first.userId),
        ),
      ),
    );
  }

  Future<void> _markCustomerMessagesRead(
    SupabaseClient client,
    String userId,
  ) async {
    try {
      await client
          .from('support_messages')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', userId)
          .eq('sender_id', userId)
          .isFilter('read_at', null);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not mark customer messages as read: $error'),
        ),
      );
    }
  }
}

class _MessageFilterBar extends StatelessWidget {
  const _MessageFilterBar({
    required this.selectedFilter,
    required this.totalCount,
    required this.unrepliedCount,
    required this.unreadCount,
    required this.onChanged,
  });

  final _SupportMessageFilter selectedFilter;
  final int totalCount;
  final int unrepliedCount;
  final int unreadCount;
  final ValueChanged<_SupportMessageFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filters = [
      (_SupportMessageFilter.all, 'All', Icons.forum_outlined, totalCount),
      (
        _SupportMessageFilter.unreplied,
        'Unreplied',
        Icons.reply_outlined,
        unrepliedCount,
      ),
      (
        _SupportMessageFilter.unread,
        'Unread',
        Icons.mark_chat_unread_outlined,
        unreadCount,
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < filters.length; index++) ...[
            if (index > 0) const SizedBox(width: 6),
            ChoiceChip(
              selected: selectedFilter == filters[index].$1,
              onSelected: (_) => onChanged(filters[index].$1),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    filters[index].$3,
                    size: 14,
                    color: selectedFilter == filters[index].$1
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(filters[index].$2, style: const TextStyle(fontSize: 11)),
                  const SizedBox(width: 5),
                  Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selectedFilter == filters[index].$1
                          ? colors.primary.withValues(alpha: .12)
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${filters[index].$4}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selectedFilter == filters[index].$1
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              selectedColor: colors.primary.withValues(alpha: .09),
              backgroundColor: colors.surface,
              side: BorderSide(
                color: selectedFilter == filters[index].$1
                    ? colors.primary.withValues(alpha: .24)
                    : colors.outlineVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({
    required this.conversations,
    required this.selectedUserId,
    required this.searchQuery,
    required this.selectedFilter,
    required this.totalCount,
    required this.unrepliedCount,
    required this.unreadCount,
    required this.emptyMessage,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onSelected,
  });

  final List<List<_SupportMessage>> conversations;
  final String? selectedUserId;
  final String searchQuery;
  final _SupportMessageFilter selectedFilter;
  final int totalCount;
  final int unrepliedCount;
  final int unreadCount;
  final String emptyMessage;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<_SupportMessageFilter> onFilterChanged;
  final ValueChanged<List<_SupportMessage>> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 42,
                  child: TextField(
                    onChanged: onSearchChanged,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search customer or message...',
                      hintStyle: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      prefixIconConstraints: const BoxConstraints(minWidth: 38),
                      suffixIcon: searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onSearchChanged(''),
                              icon: const Icon(Icons.close_rounded, size: 17),
                            ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      filled: true,
                      fillColor: colors.surfaceContainerLow.withValues(
                        alpha: .55,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: colors.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: colors.outlineVariant),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: colors.primary.withValues(alpha: .65),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _MessageFilterBar(
                  selectedFilter: selectedFilter,
                  totalCount: totalCount,
                  unrepliedCount: unrepliedCount,
                  unreadCount: unreadCount,
                  onChanged: onFilterChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      'Conversations',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Newest first',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      Icons.south_rounded,
                      size: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: conversations.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mark_chat_unread_outlined,
                            size: 34,
                            color: colors.primary.withValues(alpha: .65),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            emptyMessage,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: conversations.length,
                    separatorBuilder: (context, index) => Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant,
                    ),
                    itemBuilder: (context, index) {
                      final messages = conversations[index];
                      final latest = messages.last;
                      final unreadCount = messages
                          .where(
                            (message) =>
                                message.isFromCustomer &&
                                message.readAt == null,
                          )
                          .length;
                      final isSelected = latest.userId == selectedUserId;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primary.withValues(alpha: .09)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? colors.primary.withValues(alpha: .28)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => onSelected(messages),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 21,
                                      backgroundColor: isSelected
                                          ? colors.primary
                                          : colors.primaryContainer,
                                      foregroundColor: isSelected
                                          ? colors.onPrimary
                                          : colors.primary,
                                      child: const Icon(
                                        Icons.person_rounded,
                                        size: 21,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  _customerLabel(latest.userId),
                                                  style: TextStyle(
                                                    fontWeight: unreadCount > 0
                                                        ? FontWeight.w800
                                                        : FontWeight.w700,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                _formatTime(latest.createdAt),
                                                style: Theme.of(
                                                  context,
                                                ).textTheme.labelSmall,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              if (!latest.isFromCustomer) ...[
                                                Icon(
                                                  Icons.done_all_rounded,
                                                  size: 14,
                                                  color: colors.primary,
                                                ),
                                                const SizedBox(width: 4),
                                              ],
                                              Expanded(
                                                child: Text(
                                                  latest.body,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: unreadCount > 0
                                                        ? colors.onSurface
                                                        : colors
                                                              .onSurfaceVariant,
                                                    fontSize: 12,
                                                    height: 1.25,
                                                  ),
                                                ),
                                              ),
                                              if (unreadCount > 0)
                                                Container(
                                                  margin: const EdgeInsets.only(
                                                    left: 7,
                                                  ),
                                                  constraints:
                                                      const BoxConstraints(
                                                        minWidth: 21,
                                                      ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: colors.primary,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          20,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '$unreadCount',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      color: colors.onPrimary,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ConversationScreen extends StatelessWidget {
  const _ConversationScreen({
    required this.messages,
    required this.client,
    required this.stream,
    required this.onRefreshRead,
  });

  final List<_SupportMessage> messages;
  final SupabaseClient client;
  final Stream<List<Map<String, dynamic>>> stream;
  final VoidCallback onRefreshRead;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_customerLabel(messages.first.userId)),
      actions: [
        IconButton(
          tooltip: 'Mark customer messages read',
          onPressed: onRefreshRead,
          icon: const Icon(Icons.mark_chat_read_outlined),
        ),
      ],
    ),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _MessagesNotice(
              icon: Icons.error_outline,
              message: 'Unable to load this conversation.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          try {
            final updatedMessages =
                snapshot.data!.map(_SupportMessage.fromMap).toList()
                  ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
            return _ConversationDetail(
              messages: updatedMessages,
              client: client,
              onRefreshRead: onRefreshRead,
            );
          } on FormatException catch (error) {
            return _MessagesNotice(
              icon: Icons.warning_amber_rounded,
              message:
                  'A support message could not be displayed: ${error.message}',
            );
          }
        },
      ),
    ),
  );
}

class _ConversationDetail extends StatelessWidget {
  const _ConversationDetail({
    required this.messages,
    required this.client,
    required this.onRefreshRead,
  });

  final List<_SupportMessage> messages;
  final SupabaseClient client;
  final VoidCallback onRefreshRead;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow.withValues(alpha: .62),
              border: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.primary,
                  child: const Icon(Icons.person_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _customerLabel(messages.first.userId),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.badge_outlined,
                            size: 13,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Customer ID: ${messages.first.userId}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Mark customer messages read',
                  onPressed: onRefreshRead,
                  icon: const Icon(Icons.mark_chat_read_outlined),
                ),
                IconButton(
                  tooltip: 'Conversation options',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Customer details'),
                      content: SelectableText(messages.first.userId),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.more_horiz_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              reverse: true,
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final message = messages[messages.length - 1 - index];
                return _MessageBubble(message: message);
              },
            ),
          ),
          _ReplyComposer(client: client, userId: messages.first.userId),
        ],
      ),
    );
  }
}

class _ReplyComposer extends StatefulWidget {
  const _ReplyComposer({required this.client, required this.userId});

  final SupabaseClient client;
  final String userId;

  @override
  State<_ReplyComposer> createState() => _ReplyComposerState();
}

class _ReplyComposerState extends State<_ReplyComposer> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) return;
    final senderId = widget.client.auth.currentUser?.id;
    if (senderId == null) {
      _showError('You must be signed in to reply.');
      return;
    }

    setState(() => _sending = true);
    try {
      await widget.client.from('support_messages').insert({
        'user_id': widget.userId,
        'sender_id': senderId,
        'body': body,
      });
      if (!mounted) return;
      _controller.clear();
    } catch (error) {
      _showError('Could not send reply: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: 'Write a reply...',
                filled: true,
                fillColor: colors.surfaceContainerLow,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: colors.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: colors.primary, width: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 44,
            width: 44,
            child: IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onPrimary,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 19),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _SupportMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fromCustomer = message.isFromCustomer;
    return Align(
      alignment: fromCustomer ? Alignment.centerLeft : Alignment.centerRight,
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: constraints.maxWidth < 600
                ? constraints.maxWidth * .88
                : 520,
          ),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: fromCustomer
                  ? colors.surfaceContainerHighest
                  : colors.primary,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(fromCustomer ? 5 : 18),
                bottomRight: Radius.circular(fromCustomer ? 18 : 5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fromCustomer ? 'Customer' : 'Store',
                  style: TextStyle(
                    color: fromCustomer
                        ? colors.onSurfaceVariant
                        : colors.onPrimary.withValues(alpha: .8),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message.body,
                  style: TextStyle(
                    color: fromCustomer ? colors.onSurface : colors.onPrimary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatDateTime(message.createdAt),
                      style: TextStyle(
                        color: fromCustomer
                            ? colors.onSurfaceVariant
                            : colors.onPrimary.withValues(alpha: .75),
                        fontSize: 10,
                      ),
                    ),
                    if (!fromCustomer) ...[
                      const SizedBox(width: 5),
                      Icon(
                        Icons.done_all_rounded,
                        size: 13,
                        color: colors.onPrimary.withValues(alpha: .78),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessagesNotice extends StatelessWidget {
  const _MessagesNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 180),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _SupportMessage {
  const _SupportMessage({
    required this.userId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    required this.readAt,
  });

  final String userId;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isFromCustomer => senderId == userId;

  factory _SupportMessage.fromMap(Map<String, dynamic> row) {
    final userId = row['user_id']?.toString();
    final senderId = row['sender_id']?.toString();
    final body = row['body']?.toString();
    final createdAt = DateTime.tryParse(row['created_at']?.toString() ?? '');
    if (userId == null ||
        senderId == null ||
        body == null ||
        createdAt == null) {
      throw const FormatException(
        'A support message is missing required message fields.',
      );
    }
    return _SupportMessage(
      userId: userId,
      senderId: senderId,
      body: body,
      createdAt: createdAt,
      readAt: DateTime.tryParse(row['read_at']?.toString() ?? ''),
    );
  }
}

String _customerLabel(String userId) =>
    'Customer ${userId.substring(0, userId.length < 8 ? userId.length : 8)}';

bool _isUnrepliedConversation(List<_SupportMessage> messages) =>
    messages.isNotEmpty && messages.last.isFromCustomer;

bool _hasUnreadCustomerMessages(List<_SupportMessage> messages) =>
    messages.any((message) => message.isFromCustomer && message.readAt == null);

String _formatTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
}

String _formatDateTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  return '${local.month}/${local.day}/${local.year} ${_formatTime(local)}';
}
