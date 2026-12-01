import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum _TypewriterPhase { initialHold, deleting, emptyPause, typing, hold }

/// Presentation-only animated search hint overlay that smoothly cycles through
/// multiple [hints] with a human-like typewriter effect:
/// displays the first hint cleanly, pauses, deletes character-by-character,
/// pauses briefly, and types the next hint character-by-character in a loop.
///
/// Key UX & engineering properties:
/// - **Grapheme-safe** via [StringCharacters] (`characters`) so Arabic
///   connected text, diacritics, and emojis are never split mid-grapheme.
/// - **Zero pointer interception** (`IgnorePointer`): never interferes with
///   [TextField] focus, tap, cursor placement, or text selection.
/// - **Zero idle work while typing**: automatically hides and cancels its
///   timer whenever [controller] has non-empty text, and resumes when cleared.
/// - **Smart caret**: renders a crisp hairline vertical caret bar that hides
///   automatically while [focusNode] is focused (avoiding double cursors).
/// - **Accessibility & Reduced Motion**: honors
///   [MediaQuery.disableAnimationsOf] and [TickerMode.of].
class TypewriterAnimatedHint extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final List<String> hints;
  final TextStyle? style;
  final Color? cursorColor;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final Duration initialHoldDuration;
  final Duration holdDuration;
  final Duration typingCharDuration;
  final Duration deletingCharDuration;
  final Duration emptyPauseDuration;
  final bool showCursor;
  final bool? animate;

  const TypewriterAnimatedHint({
    super.key,
    required this.controller,
    required this.hints,
    this.focusNode,
    this.style,
    this.cursorColor,
    this.padding = EdgeInsets.zero,
    this.alignment = AlignmentDirectional.centerStart,
    this.initialHoldDuration = const Duration(milliseconds: 1400),
    this.holdDuration = const Duration(milliseconds: 1900),
    this.typingCharDuration = const Duration(milliseconds: 58),
    this.deletingCharDuration = const Duration(milliseconds: 30),
    this.emptyPauseDuration = const Duration(milliseconds: 280),
    this.showCursor = true,
    this.animate,
  });

  @override
  State<TypewriterAnimatedHint> createState() => _TypewriterAnimatedHintState();
}

class _TypewriterAnimatedHintState extends State<TypewriterAnimatedHint> {
  Timer? _stepTimer;
  Timer? _blinkTimer;

  late List<String> _sanitizedHints;
  int _phraseIndex = 0;
  int _charCount = 0;
  _TypewriterPhase _phase = _TypewriterPhase.initialHold;
  bool _cursorVisible = true;
  bool _hasText = false;
  bool _isFocused = false;
  bool _animationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _sanitizedHints = _cleanHints(widget.hints);
    _hasText = widget.controller.text.isNotEmpty;
    _isFocused = widget.focusNode?.hasFocus ?? false;
    _charCount = _currentPhraseChars.length;

    widget.controller.addListener(_handleControllerChanged);
    widget.focusNode?.addListener(_handleFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant TypewriterAnimatedHint oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
      _hasText = widget.controller.text.isNotEmpty;
    }

    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChanged);
      widget.focusNode?.addListener(_handleFocusChanged);
      _isFocused = widget.focusNode?.hasFocus ?? false;
    }

    final nextHints = _cleanHints(widget.hints);
    if (!listEquals(_sanitizedHints, nextHints)) {
      final previousPhrase =
          _sanitizedHints.isEmpty ? '' : _sanitizedHints[_phraseIndex];
      _sanitizedHints = nextHints;
      if (_sanitizedHints.isEmpty) {
        _phraseIndex = 0;
        _charCount = 0;
      } else {
        final preservedIdx = _sanitizedHints.indexOf(previousPhrase);
        if (preservedIdx >= 0) {
          _phraseIndex = preservedIdx;
          _charCount = _charCount.clamp(0, _currentPhraseChars.length);
        } else {
          _phraseIndex = 0;
          _charCount = _currentPhraseChars.length;
          _phase = _TypewriterPhase.initialHold;
        }
      }
      _syncAnimationState(restart: true);
    } else if (oldWidget.animate != widget.animate) {
      _syncAnimationState(restart: true);
    }
  }

  @override
  void dispose() {
    _cancelTimers();
    widget.controller.removeListener(_handleControllerChanged);
    widget.focusNode?.removeListener(_handleFocusChanged);
    super.dispose();
  }

  List<String> _cleanHints(List<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final h in raw) {
      final trimmed = h.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    return result;
  }

  Characters get _currentPhraseChars {
    if (_sanitizedHints.isEmpty) return Characters.empty;
    return _sanitizedHints[_phraseIndex % _sanitizedHints.length].characters;
  }

  void _handleControllerChanged() {
    final nextHasText = widget.controller.text.isNotEmpty;
    if (nextHasText == _hasText) return;
    setState(() {
      _hasText = nextHasText;
      if (!_hasText && _sanitizedHints.isNotEmpty) {
        _charCount = _currentPhraseChars.length;
        _phase = _TypewriterPhase.initialHold;
        _cursorVisible = true;
      }
    });
    _syncAnimationState(restart: !nextHasText);
  }

  void _handleFocusChanged() {
    final nextFocused = widget.focusNode?.hasFocus ?? false;
    if (nextFocused == _isFocused) return;
    setState(() => _isFocused = nextFocused);
  }

  void _syncAnimationState({bool restart = false}) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.of(context);
    final nextEnabled =
        (widget.animate ?? (!disableAnimations && tickerEnabled)) &&
            _sanitizedHints.length > 1 &&
            !_hasText;

    if (!nextEnabled) {
      _animationsEnabled = false;
      _cancelTimers();
      if (_sanitizedHints.isNotEmpty &&
          _charCount != _currentPhraseChars.length) {
        _charCount = _currentPhraseChars.length;
      }
      return;
    }

    final shouldStart = restart || !_animationsEnabled || _stepTimer == null;
    _animationsEnabled = true;
    if (shouldStart) {
      _cancelTimers();
      if (_phase == _TypewriterPhase.initialHold) {
        _scheduleNext(widget.initialHoldDuration);
      } else {
        _scheduleForCurrentPhase();
      }
    }
  }

  void _cancelTimers() {
    _stepTimer?.cancel();
    _stepTimer = null;
    _blinkTimer?.cancel();
    _blinkTimer = null;
  }

  void _startHoldBlink() {
    _blinkTimer?.cancel();
    _cursorVisible = true;
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 520), (_) {
      if (!mounted || !_animationsEnabled || _hasText) {
        _blinkTimer?.cancel();
        return;
      }
      setState(() => _cursorVisible = !_cursorVisible);
    });
  }

  void _stopHoldBlink() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
    _cursorVisible = true;
  }

  void _scheduleNext(Duration delay) {
    _stepTimer?.cancel();
    _stepTimer = Timer(delay, _onStep);
  }

  void _scheduleForCurrentPhase() {
    switch (_phase) {
      case _TypewriterPhase.initialHold:
        _stopHoldBlink();
        _scheduleNext(widget.initialHoldDuration);
      case _TypewriterPhase.deleting:
        _stopHoldBlink();
        _scheduleNext(widget.deletingCharDuration);
      case _TypewriterPhase.emptyPause:
        _stopHoldBlink();
        _scheduleNext(widget.emptyPauseDuration);
      case _TypewriterPhase.typing:
        _stopHoldBlink();
        _scheduleNext(widget.typingCharDuration);
      case _TypewriterPhase.hold:
        _startHoldBlink();
        _scheduleNext(widget.holdDuration);
    }
  }

  void _onStep() {
    if (!mounted || !_animationsEnabled || _hasText || _sanitizedHints.length <= 1) {
      _cancelTimers();
      return;
    }

    setState(() {
      switch (_phase) {
        case _TypewriterPhase.initialHold:
        case _TypewriterPhase.hold:
          _stopHoldBlink();
          _phase = _TypewriterPhase.deleting;
          if (_charCount > 0) {
            _charCount--;
          }
          if (_charCount <= 0) {
            _charCount = 0;
            _phase = _TypewriterPhase.emptyPause;
          }
        case _TypewriterPhase.deleting:
          if (_charCount > 0) {
            _charCount--;
          }
          if (_charCount <= 0) {
            _charCount = 0;
            _phase = _TypewriterPhase.emptyPause;
          }
        case _TypewriterPhase.emptyPause:
          _phraseIndex = (_phraseIndex + 1) % _sanitizedHints.length;
          _charCount = 1.clamp(0, _currentPhraseChars.length);
          _phase = _charCount >= _currentPhraseChars.length
              ? _TypewriterPhase.hold
              : _TypewriterPhase.typing;
        case _TypewriterPhase.typing:
          final targetLen = _currentPhraseChars.length;
          if (_charCount < targetLen) {
            _charCount++;
          }
          if (_charCount >= targetLen) {
            _charCount = targetLen;
            _phase = _TypewriterPhase.hold;
          }
      }
    });

    _scheduleForCurrentPhase();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasText || _sanitizedHints.isEmpty) {
      return const SizedBox.shrink();
    }

    final visibleText =
        _currentPhraseChars.take(_charCount).toString();
    final effectiveStyle = widget.style ??
        Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.55),
            );
    final caretColor = widget.cursorColor ??
        effectiveStyle?.color?.withValues(alpha: 0.8) ??
        Theme.of(context).colorScheme.primary;
    final caretHeight = ((effectiveStyle?.fontSize ?? 14.0) * 1.12).clamp(12.0, 22.0);
    final shouldRenderCaret =
        widget.showCursor && !_isFocused && _animationsEnabled;

    return IgnorePointer(
      child: Align(
        alignment: widget.alignment,
        child: Padding(
          padding: widget.padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  visibleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: effectiveStyle,
                ),
              ),
              if (shouldRenderCaret) ...[
                const SizedBox(width: 2),
                AnimatedOpacity(
                  opacity: _cursorVisible ? 0.85 : 0.0,
                  duration: const Duration(milliseconds: 140),
                  child: Container(
                    width: 1.7,
                    height: caretHeight,
                    decoration: BoxDecoration(
                      color: caretColor,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
