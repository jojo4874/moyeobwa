import 'package:flutter/material.dart';

/// 타임라인에 표시할 구간
class TimelineBlock {
  final int startMinute;
  final int endMinute;
  final Color color;

  const TimelineBlock(this.startMinute, this.endMinute, this.color);
}

/// 하루를 가로 막대로 표현하고 구간을 색칠하는 위젯
class DayTimeline extends StatelessWidget {
  final List<TimelineBlock> blocks;
  final int startHour;
  final int endHour;
  final double height;
  final Color background;

  const DayTimeline({
    super.key,
    required this.blocks,
    this.startHour = 6,
    this.endHour = 24,
    this.height = 18,
    this.background = const Color(0xFFF1F3F6),
  });

  @override
  Widget build(BuildContext context) {
    final rangeStart = startHour * 60;
    final rangeEnd = endHour * 60;
    final total = (rangeEnd - rangeStart).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Container(
            height: height,
            color: background,
            child: Stack(
              children: [
                // 3시간 간격 눈금
                for (var h = startHour + 3; h < endHour; h += 3)
                  Positioned(
                    left: (h * 60 - rangeStart) / total * width,
                    top: 0,
                    bottom: 0,
                    child: Container(width: 1, color: Colors.white),
                  ),
                for (final b in blocks)
                  if (b.endMinute > rangeStart && b.startMinute < rangeEnd)
                    Positioned(
                      left:
                          (b.startMinute.clamp(rangeStart, rangeEnd) -
                              rangeStart) /
                          total *
                          width,
                      width:
                          (b.endMinute.clamp(rangeStart, rangeEnd) -
                              b.startMinute.clamp(rangeStart, rangeEnd)) /
                          total *
                          width,
                      top: 0,
                      bottom: 0,
                      child: Container(color: b.color),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 타임라인 위의 시간 눈금 라벨
class TimelineHourLabels extends StatelessWidget {
  final int startHour;
  final int endHour;

  const TimelineHourLabels({super.key, this.startHour = 6, this.endHour = 24});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final total = (endHour - startHour).toDouble();
        return SizedBox(
          height: 14,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var h = startHour; h <= endHour; h += 3)
                Positioned(
                  left: (h - startHour) / total * width - 8,
                  child: SizedBox(
                    width: 16,
                    child: Text(
                      '$h',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
