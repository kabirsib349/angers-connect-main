import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/work_provider.dart';
import '../providers/location_provider.dart';
import '../models/work.dart';
import '../theme/theme.dart';
import 'work_detail_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  List<Marker> _workMarkers = [];
  bool _showZoomHint = false; // true sur desktop web uniquement

  @override
  void initState() {
    super.initState();
    // Afficher l'aide au zoom sur desktop web (pas sur mobile)
    if (kIsWeb) {
      // On détecte si c'est desktop via la taille d'écran au build
      // On active le hint et on le masque après 5 secondes
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final screenWidth = MediaQuery.of(context).size.width;
        if (screenWidth > 600) {
          setState(() => _showZoomHint = true);
          Future.delayed(const Duration(seconds: 5), () {
            if (mounted) setState(() => _showZoomHint = false);
          });
        }
      });
    }
    // Charger la position et les travaux
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LocationProvider>().determinePosition();
      // On s'assure que les travaux sont chargés aussi pour la carte
      context.read<WorkProvider>().loadWorks();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Écouter les changements de travaux et de position
    final workProvider = context.watch<WorkProvider>();
    final locationProvider = context.watch<LocationProvider>();

    // Générer les marqueurs
    _workMarkers = workProvider.works
        .where((w) => w.latitude != null && w.longitude != null)
        .map((w) => _buildCustomMarker(w))
        .toList();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(80),
        child: Container(
          decoration: BoxDecoration(
            gradient: AppTheme.primaryGradient.scale(0.9), // Légèrement transparent
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
             boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: SafeArea(
            child: Center(
              child: Text(
                'Carte des Travaux',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Listener pour capturer les événements scroll du pavé tactile
          // et les convertir en zoom sur la carte (contournement Flutter Web)
          Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent) {
                final delta = signal.scrollDelta.dy;
                final currentZoom = _mapController.camera.zoom;
                _mapController.move(
                  _mapController.camera.center,
                  (currentZoom - delta * 0.003).clamp(2.0, 18.0),
                );
              }
            },
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: const LatLng(47.47, -0.55), // Angers par défaut
                initialZoom: 13.0,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.angers_connect',
                ),
                MarkerLayer(
                  markers: [
                    // Position utilisateur
                     if (locationProvider.currentPosition != null)
                      Marker(
                        width: 80.0,
                        height: 80.0,
                        point: LatLng(
                          locationProvider.currentPosition!.latitude,
                          locationProvider.currentPosition!.longitude,
                        ),
                        child: Container(
                           decoration: BoxDecoration(
                            color: AppTheme.accentColor.withValues(alpha: 0.3),
                            shape: BoxShape.circle,
                           ),
                           child: Center(
                             child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: AppTheme.accentColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26, 
                                    blurRadius: 5
                                  )
                                ]
                              ),
                             ),
                           ),
                        ),
                      ),
                    
                    // Marqueurs des travaux
                    ..._workMarkers,
                  ],
                ),
              ],
            ),
          ),

          // Indicateur de chargement ou erreur de localisation
          if (locationProvider.isLoading)
            Positioned(
              top: 100,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    Text("Localisation...", style: GoogleFonts.inter(fontSize: 12)),
                  ],
                ),
              ),
            ),
            
           if (locationProvider.error != null)
             Positioned(
              top: 100,
               right: 16,
               left: 16,
              child: _LocationErrorBanner(
                error: locationProvider.error!,
                errorType: locationProvider.errorType,
                onRetry: () => context.read<LocationProvider>().determinePosition(),
              ),
             ),

          // Tooltip d'aide au zoom (desktop uniquement, disparaît après 5s)
          if (_showZoomHint)
            Positioned(
              bottom: 20,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: () => setState(() => _showZoomHint = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.mouse, color: Colors.white, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          "Molette ou pavé tactile pour zoomer · Cliquez pour fermer",
                          style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: locationProvider.currentPosition != null
          ? Container(
            decoration: const BoxDecoration(
              gradient: AppTheme.primaryGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: FloatingActionButton(
                backgroundColor: Colors.transparent,
                elevation: 0,
                onPressed: () {
                  _mapController.move(
                    LatLng(
                      locationProvider.currentPosition!.latitude,
                      locationProvider.currentPosition!.longitude,
                    ),
                    15.0,
                  );
                },
                tooltip: 'Recentrer sur ma position',
                child: const Icon(Icons.my_location),
              ),
          )
          : null,
    );
  }

  Marker _buildCustomMarker(Work work) {
    return Marker(
      width: 45,
      height: 45,
      point: LatLng(work.latitude!, work.longitude!),
      child: GestureDetector(
        onTap: () {
          // Afficher un bottom sheet custom au clic
          showModalBottomSheet(
            context: context,
            backgroundColor: Colors.transparent,
            builder: (context) => Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 5,
                    width: 40,
                    margin: const EdgeInsets.only(top: 10, bottom: 5),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.secondaryColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.construction, color: AppTheme.secondaryColor),
                    ),
                    title: Text(
                      work.title,
                      style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      work.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(context); // Fermer le bottom sheet
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => WorkDetailScreen(work: work)),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
            border: Border.all(color: AppTheme.secondaryColor, width: 2),
          ),
          child: const Center(
            child: Icon(
              Icons.construction,
              color: AppTheme.secondaryColor,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau d'erreur de localisation contextuel
class _LocationErrorBanner extends StatelessWidget {
  final String error;
  final LocationErrorType errorType;
  final VoidCallback onRetry;

  const _LocationErrorBanner({
    required this.error,
    required this.errorType,
    required this.onRetry,
  });

  /// Affiche un guide étape par étape pour activer la localisation sur iOS Safari
  void _showIosGuide(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.location_on, color: Colors.orange),
            const SizedBox(width: 8),
            Text(
              "Activer la localisation",
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Suivez ces étapes sur votre iPhone :",
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 12),
            _GuideStep(number: "1", text: "Ouvrez les Réglages de votre iPhone"),
            _GuideStep(number: "2", text: "Appuyez sur \"Safari\""),
            _GuideStep(number: "3", text: "Appuyez sur \"Localisation\""),
            _GuideStep(number: "4", text: "Sélectionnez \"Demander\" ou \"Autoriser\""),
            const SizedBox(height: 12),
            Text(
              "Puis revenez sur cette page et appuyez sur Réessayer.",
              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Fermer", style: GoogleFonts.inter(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              onRetry();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: Text(
              "Réessayer",
              style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isBlocked = errorType == LocationErrorType.permissionDeniedForever;
    final Color bgColor = Colors.orange[50]!;
    final Color borderColor = Colors.orange[200]!;
    final Color textColor = Colors.orange[900]!;
    final Color iconColor = Colors.orange[700]!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6)],
      ),
      child: Row(
        children: [
          Icon(Icons.location_off, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              error,
              style: GoogleFonts.inter(color: textColor, fontSize: 12, height: 1.4),
            ),
          ),
          const SizedBox(width: 8),
          // Si bloqué par Safari : ouvrir le guide. Sinon : réessayer directement.
          TextButton.icon(
            onPressed: isBlocked
                ? () => _showIosGuide(context)
                : onRetry,
            icon: Icon(isBlocked ? Icons.help_outline : Icons.refresh, size: 16),
            label: Text(isBlocked ? "Comment faire ?" : "Réessayer"),
            style: TextButton.styleFrom(
              foregroundColor: iconColor,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Widget d'une étape numérotée dans le guide
class _GuideStep extends StatelessWidget {
  final String number;
  final String text;

  const _GuideStep({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              color: Colors.orange,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
