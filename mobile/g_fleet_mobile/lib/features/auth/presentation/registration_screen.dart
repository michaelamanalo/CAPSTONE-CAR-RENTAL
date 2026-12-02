import 'package:flutter/material.dart';

import '../customer_auth_scope.dart';
import '../../profile/customer_profile.dart';
import '../../profile/customer_profile_controller.dart';
import 'auth_validators.dart';
import 'widgets/auth_layout.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});
  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _phone = TextEditingController();
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = CustomerProfileScope.maybeOf(context);
    final busy = controller?.saving == true || controller?.loading == true;
    final local = controller?.owner?.isBackend != true;
    void submit() {
      if (busy || controller == null || !_formKey.currentState!.validate()) {
        return;
      }
      FocusScope.of(context).unfocus();
      controller.submit(
        CustomerRegistration(
          name: _name.text,
          email: _email.text,
          phone: _phone.text,
        ),
      );
    }

    return AuthLayout(
      title: 'Create your customer profile',
      description: local
          ? 'One-time local preview registration. No backend account is created.'
          : 'Complete your customer details to continue.',
      formKey: _formKey,
      children: [
        TextFormField(
          controller: _name,
          validator: AuthValidators.fullName,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Full name',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        TextFormField(
          controller: _email,
          validator: AuthValidators.email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Email address',
            prefixIcon: Icon(Icons.mail_outline),
          ),
        ),
        TextFormField(
          controller: _phone,
          validator: (value) =>
              CustomerRegistration.normalizePhone(value ?? '') == null
              ? 'Enter a valid Philippine mobile number.'
              : null,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => submit(),
          decoration: const InputDecoration(
            labelText: 'Phone number',
            hintText: '0917 123 4567 or +63 917 123 4567',
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        const Text(
          'Contact details are unverified. They cannot recover a lost anonymous account.',
        ),
        if (local)
          const Text(
            'Development preview: personal details are saved unencrypted on this device. Do not use sensitive or real customer data.',
          ),
        if (controller?.error case final message?)
          Text(message, semanticsLabel: message),
        if (busy) const LinearProgressIndicator(),
        FilledButton(
          onPressed: busy || controller == null ? null : submit,
          child: const Text('Continue'),
        ),
        if (controller?.error != null)
          TextButton(
            onPressed: () {
              controller!.retry();
              CustomerAuthScope.maybeOf(context)?.start();
            },
            child: const Text('Retry customer profile'),
          ),
      ],
    );
  }
}
