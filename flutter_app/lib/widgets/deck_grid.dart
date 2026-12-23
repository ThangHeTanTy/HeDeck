import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/deck.dart';
import '../theme.dart';
import 'deck_tile_view.dart';

/// Lưới ô của một trang (hoặc một thư mục).
///
/// Tự đặt từng ô bằng toạ độ thay vì GridView để có ô rộng chiếm hai cột.
/// Đang sửa bố cục thì giữ một ô rồi kéo sang ô khác để đổi chỗ.
class DeckGrid extends StatelessWidget {
  final List<DeckTile> tiles;

  /// Số hàng theo thiết lập (2 hoặc 3); lưới luôn rộng 5 ô khi đặt ngang.
  final int rows;
  final bool editing;
  final Widget Function(int slot, DeckTile tile) buildTile;

  /// Thả ô [from] lên ô [to]. null: không cho kéo.
  final void Function(int from, int to)? onSwap;

  static const cols = 5;
  static const gap = 10.0;

  const DeckGrid({
    super.key,
    required this.tiles,
    required this.rows,
    required this.editing,
    required this.buildTile,
    this.onSwap,
  });

  int get capacity => rows * cols;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final landscape = c.maxWidth > c.maxHeight;
      // Dọc màn hình thì lật lưới lại cho ô khỏi bị dẹt.
      final nCols = landscape ? cols : rows;
      final nRows = landscape ? rows : cols;

      // Ô giãn theo cả hai chiều cho kín vùng trống, nhưng giới hạn tỉ lệ
      // rộng/cao để màn hình rất dài không làm ô dẹt lép.
      const minRatio = 0.7, maxRatio = 2.3;
      var cellW = (c.maxWidth - gap * (nCols - 1)) / nCols;
      var cellH = (c.maxHeight - gap * (nRows - 1)) / nRows;
      if (cellW / cellH > maxRatio) cellW = cellH * maxRatio;
      if (cellW / cellH < minRatio) cellH = cellW / minRatio;
      final gridW = cellW * nCols + gap * (nCols - 1);
      final gridH = cellH * nRows + gap * (nRows - 1);

      final cells = deckCells(tiles, capacity, nCols);
      return Center(
        child: SizedBox(
          width: gridW,
          height: gridH,
          child: Stack(
            // Ô đang chạy toả sáng ra ngoài mép một chút.
            clipBehavior: Clip.none,
            children: [
              for (final cell in cells)
                Positioned(
                  key: ValueKey('cell${cell.slot}'),
                  left: cell.col * (cellW + gap),
                  top: cell.row * (cellH + gap),
                  width: cell.span * cellW + (cell.span - 1) * gap,
                  height: cellH,
                  child: _cell(cell, cell.span * cellW + (cell.span - 1) * gap,
                      cellH),
                ),
            ],
          ),
        ),
      );
    });
  }

  Widget _cell(GridCell cell, double w, double h) {
    final tile = cell.slot < tiles.length ? tiles[cell.slot] : DeckTile.empty;
    final child = buildTile(cell.slot, tile);
    final swap = onSwap;
    if (!editing || swap == null) return child;

    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != cell.slot,
      onAcceptWithDetails: (d) {
        HapticFeedback.mediumImpact();
        swap(d.data, cell.slot);
      },
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        final body = tile.isEmpty
            ? child
            : LongPressDraggable<int>(
                data: cell.slot,
                hapticFeedbackOnStart: true,
                feedback: SizedBox(
                  width: w,
                  height: h,
                  child: Material(
                    color: Colors.transparent,
                    child: Opacity(opacity: 0.9, child: child),
                  ),
                ),
                childWhenDragging: Opacity(opacity: 0.25, child: child),
                child: child,
              );
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          foregroundDecoration: hovering
              ? BoxDecoration(
                  borderRadius:
                      BorderRadius.circular(DeckTileView.radiusFor(h)),
                  border: Border.all(color: DeckColors.accent, width: 2.5),
                )
              : null,
          child: body,
        );
      },
    );
  }
}
