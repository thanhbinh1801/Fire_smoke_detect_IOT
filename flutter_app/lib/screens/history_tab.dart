import 'package:flutter/material.dart';

import '../models/monitor_models.dart';
import '../theme/app_theme.dart';

class HistoryTab extends StatelessWidget {
  const HistoryTab({
    super.key,
    required this.history,
    required this.busy,
    required this.onClearHistory,
  });

  final List<HistoryEvent> history;
  final bool busy;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0x0FFFFFFF))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Nhật ký Cảnh báo (${history.length})',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (history.isNotEmpty)
                  TextButton.icon(
                    onPressed: busy ? null : onClearHistory,
                    icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.red),
                    label: const Text(
                      'Xóa lịch sử',
                      style: TextStyle(color: AppColors.red, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: history.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      children: [
                        Icon(Icons.shield_outlined, size: 42, color: AppColors.textMuted),
                        SizedBox(height: 10),
                        Text(
                          'Chưa có cảnh báo nào được ghi nhận',
                          style: TextStyle(
                            color: AppColors.textSoft,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Các sự kiện xác nhận phát hiện lửa sẽ tự động lưu tại đây.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: history.map((item) {
                      final isFire = item.type == 'fire';
                      final accent = isFire ? AppColors.red : AppColors.amber;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: accent.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isFire
                                  ? Icons.local_fire_department_rounded
                                  : Icons.cloud_queue_rounded,
                              color: accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isFire ? 'PHÁT HIỆN LỬA' : 'PHÁT HIỆN KHÓI',
                                          style: TextStyle(
                                            color: accent,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        item.timeStr,
                                        style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Số vùng: ${item.count} · Độ tin cậy cao nhất: ${(item.maxConf * 100).toStringAsFixed(1)}%',
                                    style: const TextStyle(
                                      color: AppColors.textSoft,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}
