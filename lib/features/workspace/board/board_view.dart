import 'package:flutter/material.dart';
import 'package:memospace/core/app_theme.dart';

enum WorkspaceBoardType { kanban, canvas }

/// Switcher pill "Kanban | Canvas" yang bisa dipakai di header normal maupun
/// direlokasi mengambang di mode Fullscreen Canvas.
class BoardTypeSwitcher extends StatelessWidget {
  final WorkspaceBoardType selectedBoard;
  final ValueChanged<WorkspaceBoardType> onChanged;
  final bool elevated;

  const BoardTypeSwitcher({
    super.key,
    required this.selectedBoard,
    required this.onChanged,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: elevated ? Colors.white.withValues(alpha: 0.94) : AppTheme.soft,
        borderRadius: BorderRadius.circular(24),
        boxShadow: elevated ? const [AppTheme.shadowCard] : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPillOption(
            label: 'Kanban',
            icon: Icons.view_column_rounded,
            isSelected: selectedBoard == WorkspaceBoardType.kanban,
            onTap: () => onChanged(WorkspaceBoardType.kanban),
          ),
          _buildPillOption(
            label: 'Canvas',
            icon: Icons.dashboard_customize_rounded,
            isSelected: selectedBoard == WorkspaceBoardType.canvas,
            onTap: () => onChanged(WorkspaceBoardType.canvas),
          ),
        ],
      ),
    );
  }

  Widget _buildPillOption({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final activeBg = elevated ? AppTheme.ink : Colors.white;
    final activeFg = elevated ? Colors.white : AppTheme.ink;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          boxShadow: (isSelected && !elevated) ? const [AppTheme.shadowSoft] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: isSelected ? activeFg : AppTheme.muted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isSelected ? activeFg : AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BoardView extends StatefulWidget {
  final Widget canvasBoard;
  final Widget kanbanBoard;
  final WorkspaceBoardType initialBoard;
  final WorkspaceBoardType? selectedBoard;
  final ValueChanged<WorkspaceBoardType>? onBoardChanged;

  const BoardView({
    super.key,
    required this.canvasBoard,
    required this.kanbanBoard,
    this.initialBoard = WorkspaceBoardType.kanban,
    this.selectedBoard,
    this.onBoardChanged,
  });

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  late WorkspaceBoardType _internalBoard = widget.initialBoard;

  WorkspaceBoardType get _currentBoard =>
      widget.selectedBoard ?? _internalBoard;

  void _selectBoard(WorkspaceBoardType next) {
    if (widget.onBoardChanged != null) {
      widget.onBoardChanged!(next);
    } else {
      setState(() => _internalBoard = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header row matching `section === "Hybrid Board"` in App.tsx
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hybrid Board',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Drag cards to organize your team’s work.',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.faint,
                    ),
                  ),
                ],
              ),
            ),
            BoardTypeSwitcher(
              selectedBoard: _currentBoard,
              onChanged: _selectBoard,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_currentBoard == WorkspaceBoardType.kanban)
          widget.kanbanBoard
        else
          widget.canvasBoard,
      ],
    );
  }
}
