import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme.dart';
import '../presentation/blocs/earnings/earnings_cubit.dart';
import '../presentation/widgets/skeleton_wrapper.dart';

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  @override
  void initState() {
    super.initState();
    context.read<EarningsCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    return BlocBuilder<EarningsCubit, EarningsState>(
      builder: (context, state) {
        final loading = state is EarningsInitial || state is EarningsLoading;
        final rides = state is EarningsLoaded ? state.rides : const [];
        final error = state is EarningsFailure ? state.message : null;
        final total = rides.fold<double>(
          0,
          (sum, r) => sum + ((r['final_fare'] ?? 0) as num).toDouble(),
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Earnings'),
            actions: [
              IconButton(
                onPressed: () => context.read<EarningsCubit>().load(),
                icon: const Icon(Icons.refresh),
              )
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => context.read<EarningsCubit>().load(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
              children: [
                SkeletonWrapper(
                  loading: loading,
                  skeletonChild: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total earnings',
                          style: TextStyle(fontSize: 13, color: muted)),
                      const Text(
                        '₹0',
                        style: TextStyle(
                            fontSize: 48, fontWeight: FontWeight.w800),
                      ),
                      Text('0 completed rides', style: TextStyle(color: muted)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total earnings',
                          style: TextStyle(fontSize: 13, color: muted)),
                      Text(
                        '₹${total.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 48, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${rides.length} completed rides',
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Recent Earnings',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 14),
                if (error != null)
                  Text(
                    error,
                    style: const TextStyle(
                      color: CarrColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                SkeletonWrapper(
                  loading: loading,
                  skeletonChild: Column(
                    children: List.generate(
                      4,
                      (_) => const Card(
                        margin: EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: SizedBox(width: 38, height: 38),
                          title: Text(
                            'Pickup → Drop',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text('Local'),
                          trailing: Text(
                            '₹0',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      if (!loading && rides.isEmpty)
                        Text('No completed rides yet.',
                            style: TextStyle(color: muted)),
                      ...rides.map(
                        (r) => Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color:
                                    CarrColors.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                Icons.payments_outlined,
                                size: 19,
                                color: CarrColors.brand(context),
                              ),
                            ),
                            title: Text(
                              '${r['pickup_title'] ?? r['pickup_location']} → ${r['drop_title'] ?? r['drop_location']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (r['pickup_title'] != null ||
                                    r['drop_title'] != null)
                                  Text(
                                    '${r['pickup_location']} → ${r['drop_location']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        TextStyle(color: muted, fontSize: 10),
                                  ),
                                Text(
                                  r['ride_type'] == 'local'
                                      ? 'Local'
                                      : 'City to City',
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                              ],
                            ),
                            trailing: Text(
                              '₹${r['final_fare']}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: CarrColors.brand(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
