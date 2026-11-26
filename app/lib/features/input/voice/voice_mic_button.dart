import 'package:flutter/material.dart';

/// 입력바의 마이크 버튼. 듣는 동안은 아이콘이 커졌다 작아지고 바탕색이 primary↔tertiary
/// 로 왕복해 '듣고 있다'를 알린다(로딩 중 스파클과 같은 신호). 다시 누르면 멈춘다.
///
/// [filled] 가 false 면 쉬는 동안은 바탕 없는 아이콘이다 — 입력창 바로 옆에 둘 때(11-26,
/// 오른쪽 끝의 눈에 띄는 자리는 사진 버튼에 내주었다). 듣는 동안은 늘 채워 둔다.
class VoiceMicButton extends StatefulWidget {
  const VoiceMicButton({
    super.key,
    required this.listening,
    required this.tooltip,
    required this.onPressed,
    this.filled = true,
  });

  final bool listening;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled;

  @override
  State<VoiceMicButton> createState() => _VoiceMicButtonState();
}

class _VoiceMicButtonState extends State<VoiceMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceMicButton old) {
    super.didUpdateWidget(old);
    if (old.listening != widget.listening) _sync();
  }

  /// 움직임 줄이기 설정이면 색만 바꾸고 흔들지 않는다.
  void _sync() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.listening && !still) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!widget.listening) {
      return widget.filled
          ? IconButton.filled(
              tooltip: widget.tooltip,
              icon: const Icon(Icons.mic_none_rounded),
              onPressed: widget.onPressed,
            )
          : IconButton(
              tooltip: widget.tooltip,
              icon: const Icon(Icons.mic_none_rounded),
              onPressed: widget.onPressed,
            );
    }
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return IconButton.filled(
          tooltip: widget.tooltip,
          style: IconButton.styleFrom(
            backgroundColor: Color.lerp(scheme.primary, scheme.tertiary, t),
            foregroundColor: scheme.onPrimary,
          ),
          icon: Transform.scale(
            scale: 0.9 + 0.25 * t,
            child: const Icon(Icons.mic_rounded),
          ),
          onPressed: widget.onPressed,
        );
      },
    );
  }
}
