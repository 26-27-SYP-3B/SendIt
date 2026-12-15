import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Verifies a complete one-time code and reports whether it was accepted.
typedef InputVerifier = Future<bool> Function(String);

/// A single, autofill-enabled input for a numeric one-time code.
class MultiDigitCodeInput extends StatefulWidget {
  const MultiDigitCodeInput({
    super.key,
    required this.onSubmit,
    this.length = 6,
    this.isSmall = false,
    this.focusNode,
    this.code = '',
  });

  final InputVerifier onSubmit;
  final int length;
  final bool isSmall;
  final FocusNode? focusNode;
  final String code;

  @override
  State<MultiDigitCodeInput> createState() => _MultiDigitCodeInputState();
}

class _MultiDigitCodeInputState extends State<MultiDigitCodeInput> {
  late final _controller = TextEditingController(text: widget.code);
  bool _submitting = false;
  bool _failed = false;

  @override
  void didUpdateWidget(covariant MultiDigitCodeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code && _controller.text != widget.code) {
      _controller.text = widget.code;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(String code) async {
    if (_submitting) return;
    if (code.length != widget.length) {
      if (_failed) setState(() => _failed = false);
      return;
    }
    setState(() {
      _submitting = true;
      _failed = false;
    });
    bool accepted = false;
    try {
      accepted = await widget.onSubmit(code);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _failed = !accepted;
        });
        if (!accepted && _controller.text == code) {
          _controller.selection =
              TextSelection(baseOffset: 0, extentOffset: code.length);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final german = Localizations.localeOf(context).languageCode == 'de';
    return TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      autofocus: true,
      readOnly: _submitting,
      autofillHints: const [AutofillHints.oneTimeCode],
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(widget.length),
      ],
      onChanged: _submit,
      onSubmitted: _submit,
      decoration: InputDecoration(
        labelText: german ? 'Verifizierungscode' : 'Verification code',
        isDense: widget.isSmall,
        errorText: _failed
            ? (german
                ? 'Prüfe den Code oder fordere einen neuen an.'
                : 'Check the code or request a new one.')
            : null,
        suffixIcon: _submitting
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
      ),
    );
  }
}
