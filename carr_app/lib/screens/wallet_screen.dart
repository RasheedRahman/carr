import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../presentation/blocs/wallet/wallet_cubit.dart';
import '../core/theme.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  @override
  void initState() {
    super.initState();
    context.read<WalletCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    return BlocBuilder<WalletCubit, WalletState>(
      builder: (context, state) {
        final loading = state is WalletInitial || state is WalletLoading;
        final data = state is WalletLoaded ? state.data : null;
        final error = state is WalletFailure ? state.message : null;
        final balance = (data?['balance'] as num?)?.toDouble() ?? 0.0;
        final transactions =
            (data?['transactions'] as List<dynamic>?) ?? const [];

        return Scaffold(
          appBar: AppBar(title: const Text('Wallet')),
          body: RefreshIndicator(
            onRefresh: () => context.read<WalletCubit>().load(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: CarrColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text('Wallet balance',
                          style: TextStyle(fontSize: 13, color: muted)),
                      const SizedBox(height: 4),
                      Text('₹${balance.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              color: CarrColors.accent)),
                      const SizedBox(height: 8),
                      Text('Currency: INR',
                          style: TextStyle(fontSize: 11, color: muted)),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text('Transactions',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 8),
                if (loading && transactions.isEmpty)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.all(20),
                          child: CircularProgressIndicator())),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(error,
                          style: const TextStyle(color: CarrColors.danger))),
                if (!loading && transactions.isEmpty)
                  Text('No transactions yet.', style: TextStyle(color: muted)),
                ...transactions.map((t) {
                  final amount = (t['amount'] as num?)?.toDouble() ?? 0.0;
                  final desc = (t['description'] ?? '').toString();
                  final kind = (t['kind'] ?? '').toString();
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: amount >= 0
                          ? const Icon(Icons.arrow_upward,
                              color: CarrColors.success)
                          : const Icon(Icons.arrow_downward,
                              color: CarrColors.danger),
                      title: Text(desc,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text(
                          '$kind · ${t['created_at']?.toString() ?? ''}',
                          style: TextStyle(fontSize: 11, color: muted)),
                      trailing: Text('₹${amount.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14)),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}
