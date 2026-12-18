import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'request_models.dart';
import 'request_service.dart';

class CreateRequestScreen extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const CreateRequestScreen({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  late final RequestService _requestService;

  List<RequestCategory> _categories = const [];
  String? _selectedApartmentId;
  String? _selectedCategoryId;

  bool _isLoadingCategories = true;
  String? _categoriesLoadError;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _requestService = RequestService(widget.apiClient);
    if (widget.apartments.isNotEmpty) {
      _selectedApartmentId = widget.apartments.first.id;
    }
    _loadCategories();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _isLoadingCategories = true;
      _categoriesLoadError = null;
    });
    try {
      final list = await _requestService.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = list;
        if (list.isNotEmpty) {
          final stillValid = list.any((c) => c.id == _selectedCategoryId);
          if (!stillValid) {
            _selectedCategoryId = list.first.id;
          }
        } else {
          _selectedCategoryId = null;
        }
        _isLoadingCategories = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _categoriesLoadError = e.message;
        _isLoadingCategories = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categoriesLoadError = 'Không thể tải danh mục phản ánh.';
        _isLoadingCategories = false;
      });
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedApartmentId == null || _selectedCategoryId == null) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final created = await _requestService.createServiceRequest(
        apartmentId: _selectedApartmentId!,
        categoryId: _selectedCategoryId!,
        title: _titleController.text,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã gửi phản ánh ${created.requestNumber} thành công.'),
          backgroundColor: const Color(0xFF15803D),
        ),
      );
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _mapErrorMessage(e);
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Lỗi kết nối tới máy chủ. Vui lòng thử lại.';
        _isSubmitting = false;
      });
    }
  }

  String _mapErrorMessage(ApiException e) {
    switch (e.code) {
      case 'APARTMENT_NOT_OWNED':
        return 'Bạn không còn quyền gửi phản ánh cho căn hộ này.';
      case 'CATEGORY_NOT_FOUND':
        return 'Danh mục phản ánh không tồn tại hoặc đã ngừng áp dụng.';
      case 'INVALID_INPUT':
        return 'Dữ liệu nhập chưa hợp lệ. Vui lòng kiểm tra lại.';
      default:
        return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasApartments = widget.apartments.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Gửi phản ánh mới'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: SafeArea(
        child: !hasApartments
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Bạn cần sở hữu ít nhất một căn hộ để gửi phản ánh tới Ban quản lý.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B)),
                  ),
                ),
              )
            : _isLoadingCategories
            ? const Center(child: CircularProgressIndicator())
            : _categoriesLoadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 44,
                        color: Color(0xFFDC2626),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _categoriesLoadError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF1E293B),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _loadCategories,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Color(0xFFDC2626),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: Color(0xFFB91C1C),
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      DropdownButtonFormField<String>(
                        initialValue: _selectedApartmentId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Căn hộ liên quan *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.apartment_rounded),
                        ),
                        items: widget.apartments
                            .map(
                              (apt) => DropdownMenuItem(
                                value: apt.id,
                                child: Text(
                                  'Căn ${apt.apartmentNumber} · Tầng ${apt.floorNumber}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _isSubmitting
                            ? null
                            : (val) =>
                                  setState(() => _selectedApartmentId = val),
                        validator: (val) => (val == null || val.isEmpty)
                            ? 'Vui lòng chọn căn hộ.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedCategoryId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Danh mục phản ánh *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: _categories
                            .map(
                              (cat) => DropdownMenuItem(
                                value: cat.id,
                                child: Text(cat.name),
                              ),
                            )
                            .toList(),
                        onChanged: _isSubmitting
                            ? null
                            : (val) =>
                                  setState(() => _selectedCategoryId = val),
                        validator: (val) => (val == null || val.isEmpty)
                            ? 'Vui lòng chọn danh mục.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _titleController,
                        enabled: !_isSubmitting,
                        maxLength: 250,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Tiêu đề phản ánh *',
                          hintText: 'Ví dụ: Đèn hành lang tầng 1 không sáng',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          final trimmed = val?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Vui lòng nhập tiêu đề phản ánh.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _descriptionController,
                        enabled: !_isSubmitting,
                        maxLines: 5,
                        maxLength: 4000,
                        decoration: const InputDecoration(
                          labelText: 'Nội dung chi tiết *',
                          hintText:
                              'Mô tả rõ vị trí, thời gian và tình trạng sự cố để Ban quản lý hỗ trợ...',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          final trimmed = val?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Vui lòng nhập nội dung chi tiết.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF263852),
                          ),
                          onPressed: (_isSubmitting || _categories.isEmpty)
                              ? null
                              : _submit,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 18),
                          label: Text(
                            _isSubmitting ? 'Đang gửi...' : 'Gửi phản ánh',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
