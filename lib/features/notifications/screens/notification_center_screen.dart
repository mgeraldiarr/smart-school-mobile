import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../models/app_notification.dart';
import '../notification_router.dart';
import '../providers/notification_provider.dart';

/// Pusat notifikasi guru dan wali murid (GET /notifications). Isinya dibuat
/// server saat ada kejadian nyata: presensi, nilai, jadwal, wali kelas.
///
/// Ketuk = tandai dibaca lalu buka tab terkait (lewat [NotificationRouter]).
/// Geser ke kiri = hapus. Server menghapus otomatis setelah 30 hari.
class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  State<NotificationCenterScreen> createState() => _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<NotificationProvider>().refresh());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 300) context.read<NotificationProvider>().loadMore();
  }

  Future<void> _markAll(NotificationProvider p) async {
    await p.markAllRead();
    _showError(p);
  }

  void _open(NotificationProvider p, AppNotification n) {
    p.markRead(n);
    // Kerangka tab menutup layar ini lalu pindah ke tab tujuan.
    NotificationRouter.open(n.type, n.data);
  }

  Future<void> _remove(NotificationProvider p, AppNotification n) async {
    if (!await p.remove(n)) _showError(p);
  }

  Future<void> _removeRead(NotificationProvider p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus notifikasi?'),
        content: const Text('Semua notifikasi yang sudah dibaca akan dihapus. Yang belum dibaca tetap ada.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!await p.removeRead()) _showError(p);
  }

  void _showError(NotificationProvider p) {
    if (!mounted || p.errorMessage == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(p.errorMessage!), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<NotificationProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FD),
      body: Column(
        children: [
          _header(p),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.brandBlue,
              onRefresh: p.refresh,
              child: ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                children: _content(p),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(NotificationProvider p) {
    if (p.isLoading && p.items.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: Center(child: CircularProgressIndicator(color: AppColors.brandBlue)),
        ),
      ];
    }
    if (p.items.isEmpty) {
      return [
        _message(
          p.errorMessage ?? 'Belum ada notifikasi.',
          icon: p.errorMessage != null ? Icons.cloud_off_rounded : Icons.notifications_none_rounded,
          onRetry: p.errorMessage != null ? p.refresh : null,
        ),
      ];
    }

    final now = DateTime.now();
    final widgets = <Widget>[];
    String? group;
    for (final n in p.items) {
      final local = n.createdAt.toLocal();
      final label = notificationGroupLabel(local, now);
      if (label != group) {
        if (group != null) widgets.add(const SizedBox(height: 8));
        widgets
          ..add(_sectionLabel(label))
          ..add(const SizedBox(height: 12));
        group = label;
      }
      widgets.add(
        Padding(
          key: ValueKey(n.id),
          padding: const EdgeInsets.only(bottom: 14),
          child: Dismissible(
            key: ValueKey('dismiss-${n.id}'),
            direction: DismissDirection.endToStart,
            background: const _DeleteBackground(),
            onDismissed: (_) => _remove(p, n),
            child: _NotificationCard(item: n, time: DateFormat('HH.mm').format(local), onTap: () => _open(p, n)),
          ),
        ),
      );
    }
    if (p.isLoadingMore) {
      widgets.add(const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    }
    return widgets;
  }

  Widget _header(NotificationProvider p) {
    final unread = p.unreadCount;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Row(
            children: [
              Material(
                color: const Color(0xFFEAF3FE),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(14),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.chevron_left_rounded, color: AppColors.brandBlue, size: 26),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pusat Notifikasi',
                      style: GoogleFonts.poppins(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unread > 0 ? '$unread notifikasi belum dibaca' : 'Semua notifikasi telah dibaca',
                      style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: p.hasRead ? () => _removeRead(p) : null,
                tooltip: 'Hapus yang sudah dibaca',
                icon: const Icon(Icons.delete_sweep_outlined),
                color: AppColors.textMuted,
                visualDensity: VisualDensity.compact,
              ),
              TextButton(
                onPressed: unread > 0 ? () => _markAll(p) : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Tandai dibaca',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: unread > 0 ? AppColors.brandBlue : AppColors.textMuted.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String title) => Text(
    title,
    style: GoogleFonts.poppins(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF8A99AD),
      letterSpacing: 0.8,
    ),
  );

  Widget _message(String text, {required IconData icon, VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 60),
    child: Column(
      children: [
        Icon(icon, size: 42, color: AppColors.textMuted.withValues(alpha: 0.6)),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.textMuted),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ],
    ),
  );
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: 24),
    decoration: BoxDecoration(color: const Color(0xFFFDE7E7), borderRadius: BorderRadius.circular(18)),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Hapus', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w700)),
        SizedBox(width: 8),
        Icon(Icons.delete_outline_rounded, color: Color(0xFFC62828)),
      ],
    ),
  );
}

class _NotificationCard extends StatelessWidget {
  final AppNotification item;
  final String time;
  final VoidCallback onTap;

  const _NotificationCard({required this.item, required this.time, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final kind = item.kind;
    final unread = item.isUnread;

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: unread ? const Color(0xFFBFD9F6) : AppColors.border,
          width: unread ? 1.2 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: kind.background, borderRadius: BorderRadius.circular(14)),
                child: Icon(kind.icon, color: kind.color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (unread)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(bottom: 3),
                                decoration: const BoxDecoration(color: Color(0xFF2B7DE9), shape: BoxShape.circle),
                              )
                            else
                              const SizedBox(height: 11),
                            Text(time, style: GoogleFonts.poppins(fontSize: 10.5, color: const Color(0xFF94A3B8))),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.body,
                      style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
