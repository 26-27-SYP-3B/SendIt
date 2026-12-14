import 'package:clerk_flutter/src/widgets/control/clerk_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A reusable and Clerk styled [TextFormField].
///
class ClerkTextFormField extends StatelessWidget {
  /// Constructs a new [ClerkTextFormField].
  const ClerkTextFormField({
    super.key,
    this.label,
    this.isOptional,
    this.obscureText,
    this.autofocus = false,
    this.isMissing = false,
    this.inputFormatter,
    this.focusNode,
    this.onChanged,
    this.onSubmit,
    this.initial,
    this.onObscure,
    this.validator,
    this.trailing,
    this.hint,
  });

  /// Report changes back to calling widget
  final ValueChanged<String>? onChanged;

  /// Callback for when field submitted
  final ValueChanged<String>? onSubmit;

  /// Optional label.
  final String? label;

  /// Is this field optional?
  final bool? isOptional;

  /// can we see the text or not?
  final bool? obscureText;

  /// Should the input box immediately take focus?
  final bool autofocus;

  /// Do we need to mark this field as required?
  final bool isMissing;

  /// A [TextInputFormatter] to normalise input text
  final TextInputFormatter? inputFormatter;

  /// An optional focus node
  final FocusNode? focusNode;

  /// function to change obscurity
  final VoidCallback? onObscure;

  /// Is the string valid yet?
  /// NB: NOT a [FormFieldValidator], just returns a boolean
  final bool Function(String?)? validator;

  /// initial value
  final String? initial;

  /// A widget for the end of the label
  final Widget? trailing;

  /// Hint text
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _TextField(
          label: label,
          isOptional: isOptional == true,
          isMissing: isMissing,
          obscureText: obscureText,
          onChanged: onChanged,
          onSubmit: onSubmit,
          initial: initial,
          onObscure: onObscure,
          validator: validator,
          autofocus: autofocus,
          focusNode: focusNode,
          inputFormatter: inputFormatter,
          hint: hint,
        ),
        if (trailing case final trailing?)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: trailing,
          ),
      ],
    );
  }
}

class _TextField extends StatefulWidget {
  const _TextField({
    this.label,
    required this.isOptional,
    required this.isMissing,
    required this.obscureText,
    required this.onChanged,
    required this.onSubmit,
    required this.initial,
    required this.onObscure,
    required this.validator,
    required this.autofocus,
    this.inputFormatter,
    this.focusNode,
    this.hint,
  });

  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmit;
  final String? label;
  final bool isOptional;
  final bool isMissing;
  final bool? obscureText;
  final bool autofocus;
  final FocusNode? focusNode;
  final VoidCallback? onObscure;
  final bool Function(String?)? validator;
  final TextInputFormatter? inputFormatter;
  final String? initial;
  final String? hint;

  List<TextInputFormatter>? get inputFormatters => switch (inputFormatter) {
        TextInputFormatter formatter => [formatter],
        _ => null,
      };

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
  late bool _obscure = widget.obscureText ?? false;

  @override
  void didUpdateWidget(covariant _TextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.obscureText != oldWidget.obscureText) {
      _obscure = widget.obscureText ?? false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = ClerkAuth.localizationsOf(context);
    final german = Localizations.localeOf(context).languageCode == 'de';
    final label = widget.label;
    return Padding(
        padding:
            EdgeInsets.only(top: MediaQuery.textScalerOf(context).scale(10)),
        child: TextFormField(
          initialValue: widget.initial,
          autofocus: widget.autofocus,
          focusNode: widget.focusNode,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onSubmit,
          obscureText: _obscure,
          autocorrect: widget.obscureText == null,
          validator: (text) => widget.validator?.call(text) == false
              ? (german ? 'Prüfe deine Eingabe.' : 'Check your entry.')
              : null,
          inputFormatters: widget.inputFormatters,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            labelText: label != null && widget.isOptional
                ? '$label ${localizations.optional}'
                : label,
            hintText: widget.hint,
            errorText: widget.isMissing
                ? (german ? 'Fülle dieses Feld aus.' : 'Fill in this field.')
                : null,
            suffixIcon: widget.obscureText == null
                ? null
                : IconButton(
                    tooltip: _obscure
                        ? (german ? 'Passwort anzeigen' : 'Show password')
                        : (german ? 'Passwort ausblenden' : 'Hide password'),
                    onPressed: () {
                      if (widget.onObscure case final toggle?) {
                        toggle();
                      } else {
                        setState(() => _obscure = !_obscure);
                      }
                    },
                    icon: Icon(_obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                  ),
          ),
        ));
  }
}
