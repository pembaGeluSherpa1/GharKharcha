import 'package:flutter/material.dart';

class VoiceMicButton extends StatefulWidget {
  final bool isListening;
  final VoidCallback onTap;

  const VoiceMicButton({
    super.key,
    required this.isListening,
    required this.onTap,
  });

  @override
  State<VoiceMicButton> createState() => _VoiceMicButtonState();
}

class _VoiceMicButtonState extends State<VoiceMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);

    _scale = Tween<double>(begin: 1.0, end: 1.18).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listening = widget.isListening;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (_, child) {
          return Transform.scale(
            scale: listening ? _scale.value : 1.0,
            child: child,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: listening ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32),
            boxShadow: [
              BoxShadow(
                color: (listening
                        ? const Color(0xFFD32F2F)
                        : const Color(0xFF2E7D32))
                    .withValues(alpha: 0.35),
                blurRadius: listening ? 16 : 8,
                spreadRadius: listening ? 2 : 0,
              ),
            ],
          ),
          child: Icon(
            listening ? Icons.stop_rounded : Icons.mic_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
    );
  }
}
