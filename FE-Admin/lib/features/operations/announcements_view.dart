import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'operations_models.dart';

class AnnouncementsView extends StatefulWidget {
  final ApiClient apiClient;
  const AnnouncementsView({super.key, required this.apiClient});

  @override
  State<AnnouncementsView> createState() => _AnnouncementsViewState();
}

class _AnnouncementsViewState extends State<AnnouncementsView> {
  bool _loading = true;
  bool _updatingPublication = false;
  String? _error;
  String? _filterStatus;

  List<AnnouncementItem> _items = const [];
  List<ApartmentSummary> _apartments = const [];

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  Future<void> _initLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final aptRes = await widget.apiClient.get('/apartments');
      final rawApts = (aptRes['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _apartments = rawApts
            .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      });
      await _fetchAnnouncements();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải thông báo.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _fetchAnnouncements() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final query = _filterStatus == null ? '' : '?status=$_filterStatus';
    try {
      final res = await widget.apiClient.get('/announcements$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _items = raw
            .map((e) => AnnouncementItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải danh sách thông báo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({AnnouncementItem? draft}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AnnouncementEditorModal(
        apiClient: widget.apiClient,
        apartments: _apartments,
        draft: draft,
      ),
    );
    if (saved == true && mounted) _fetchAnnouncements();
  }

  Future<void> _updatePublication(
    AnnouncementItem item, {
    required bool publish,
  }) async {
    if (_updatingPublication) return;
    setState(() => _updatingPublication = true);
    final action = publish ? 'publish' : 'archive';
    try {
      await widget.apiClient.post('/announcements/${item.id}/$action', body: {});
      if (mounted) await _fetchAnnouncements();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        final label = publish ? 'đăng' : 'lưu trữ';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể $label thông báo. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingPublication = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Thông báo Tòa nhà',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Tạo nháp, đăng thông báo toàn tòa hoặc theo căn hộ và lưu trữ (ANNC-01).',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.campaign_outlined, size: 18),
                label: const Text('Tạo thông báo'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _filterStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Trạng thái',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Tất cả')),
                      DropdownMenuItem(
                          value: 'DRAFT', child: Text('DRAFT (Nháp)')),
                      DropdownMenuItem(
                          value: 'PUBLISHED', child: Text('PUBLISHED (Đã đăng)')),
                      DropdownMenuItem(
                          value: 'ARCHIVED', child: Text('ARCHIVED (Lưu trữ)')),
                    ],
                    onChanged: (v) {
                      setState(() => _filterStatus = v);
                      _fetchAnnouncements();
                    },
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _fetchAnnouncements,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Làm mới'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(_error!,
                            style: const TextStyle(color: Color(0xFFB91C1C))),
                      )
                    : _items.isEmpty
                        ? const Center(
                            child: Text(
                              'Chưa có thông báo nào.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final item = _items[idx];
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: const Color(0xFFCBD5E1)),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 10,
                                      children: [
                                        Text(
                                          item.title,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          '${item.status} · ${item.audience == 'ALL' ? 'Toàn tòa' : '${item.apartments.length} căn'}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: item.status == 'PUBLISHED'
                                                ? const Color(0xFF15803D)
                                                : item.status == 'DRAFT'
                                                    ? const Color(0xFFD97706)
                                                    : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      item.content,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        if (item.status == 'DRAFT') ...[
                                          OutlinedButton(
                                            onPressed: _updatingPublication
                                                ? null
                                                : () => _openEditor(draft: item),
                                            child: const Text('Sửa nháp'),
                                          ),
                                          FilledButton(
                                            onPressed: _updatingPublication
                                                ? null
                                                : () => _updatePublication(
                                                    item, publish: true),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF15803D),
                                            ),
                                            child: const Text('Đăng thông báo'),
                                          ),
                                        ],
                                        if (item.status != 'ARCHIVED')
                                          TextButton(
                                            onPressed: _updatingPublication
                                                ? null
                                                : () => _updatePublication(
                                                    item, publish: false),
                                            child: const Text('Lưu trữ'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class _AnnouncementEditorModal extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;
  final AnnouncementItem? draft;

  const _AnnouncementEditorModal({
    required this.apiClient,
    required this.apartments,
    this.draft,
  });

  @override
  State<_AnnouncementEditorModal> createState() =>
      _AnnouncementEditorModalState();
}

class _AnnouncementEditorModalState extends State<_AnnouncementEditorModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  late String _audience;
  final Set<String> _selectedApartmentIds = {};
  bool _publishNow = true;
  bool _saving = false;
  String? _error;

  bool get _isEditingDraft => widget.draft != null;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.draft?.title ?? '');
    _contentCtrl = TextEditingController(text: widget.draft?.content ?? '');
    _audience = widget.draft?.audience ?? 'ALL';
    if (widget.draft != null) {
      _selectedApartmentIds
          .addAll(widget.draft!.apartments.map((a) => a.id));
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_audience == 'APARTMENTS' && _selectedApartmentIds.isEmpty) {
      setState(() => _error = 'Chọn ít nhất 1 căn hộ nhận thông báo.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final body = <String, dynamic>{
      'title': _titleCtrl.text.trim(),
      'content': _contentCtrl.text.trim(),
      'audience': _audience,
      if (_audience == 'APARTMENTS')
        'apartmentIds': _selectedApartmentIds.toList(),
    };

    try {
      if (_isEditingDraft) {
        await widget.apiClient.put(
          '/announcements/${widget.draft!.id}',
          body: body,
        );
      } else {
        body['publish'] = _publishNow;
        await widget.apiClient.post('/announcements', body: body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể lưu thông báo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEditingDraft ? 'Sửa bản nháp thông báo' : 'Tạo thông báo mới',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Text(_error!,
                      style: const TextStyle(
                          color: Color(0xFFB91C1C), fontSize: 12)),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tiêu đề *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Nhập tiêu đề.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _contentCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Nội dung *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Nhập nội dung.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _audience,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Phạm vi gửi *',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'ALL', child: Text('Toàn tòa nhà (ALL)')),
                    DropdownMenuItem(
                        value: 'APARTMENTS',
                        child: Text('Các căn chỉ định (APARTMENTS)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _audience = v);
                  },
                ),
                if (_audience == 'APARTMENTS') ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: widget.apartments.map((a) {
                      final selected = _selectedApartmentIds.contains(a.id);
                      return FilterChip(
                        label: Text(a.apartmentNumber),
                        selected: selected,
                        onSelected: (val) => setState(() {
                          if (val) {
                            _selectedApartmentIds.add(a.id);
                          } else {
                            _selectedApartmentIds.remove(a.id);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ],
                if (!_isEditingDraft) ...[
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _publishNow,
                    onChanged: (v) => setState(() => _publishNow = v ?? false),
                    title: const Text('Đăng công khai ngay (publish: true)'),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(_saving ? 'Đang lưu...' : 'Lưu thông báo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
