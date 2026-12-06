class PaymentInstructions {
  const PaymentInstructions({
    this.methods = const {
      'GCash': 'DEMONSTRATION ONLY - no payable GCash account is configured.',
      'Maya': 'DEMONSTRATION ONLY - no payable Maya account is configured.',
      'Bank transfer': 'DEMONSTRATION ONLY - no bank account is configured.',
      'Rental shop': 'DEMONSTRATION ONLY - arrange physical payment with SGT Car Rentals in person.',
    },
  });
  final Map<String, String> methods;
}
