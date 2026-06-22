import 'package:eval/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'dart:convert';

final String baseUrl = dotenv.env['BASE_URL'] ?? "";

class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> with TickerProviderStateMixin {
  String? userRole;
  bool isLoading = true;
  List<Map<String, dynamic>> results = [];
  final TextEditingController _secretKeyController = TextEditingController();
  final TextEditingController _rollNumberController = TextEditingController();
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
    _getUserRole();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _secretKeyController.dispose();
    _rollNumberController.dispose();
    super.dispose();
  }

  Future<void> _getUserRole() async {
    setState(() => isLoading = true);

    try {
      // Get user role from SupabaseService
      String role = await SupabaseService().getSavedUserRole();

      await Future.delayed(const Duration(seconds: 1));

      setState(() {
        userRole = role;
        isLoading = false;
      });

      if (userRole == 'teacher') {
        _fetchTeacherExams();
      }

      _fadeController.forward();
    } catch (e) {
      setState(() => isLoading = false);
      _showErrorSnackBar('Failed to load user role: $e');
    }
  }

  Future<void> _fetchTeacherExams() async {
    setState(() => isLoading = true);

    try {
      String teacherEmail = await SupabaseService().getSavedUserEmail();

      final response = await http.get(
        Uri.parse('$baseUrl/get_teacher_evaluations/$teacherEmail'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          setState(() {
            results = List<Map<String, dynamic>>.from(data['data']);
            isLoading = false;
          });
        } else {
          throw Exception('Failed to fetch evaluations');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      setState(() => isLoading = false);
      _showErrorSnackBar('Failed to fetch evaluations: $e');
    }
  }

  Future<void> _fetchStudentResult(String secretKey, [String? rollNumber]) async {
    if (secretKey.trim().isEmpty) {
      _showErrorSnackBar('Please enter a valid Exam key');
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/get_evaluation_result/$secretKey'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final evaluationData = data['data']['evaluation_data'];
          List<Map<String, dynamic>> allStudents = List<Map<String, dynamic>>.from(
              evaluationData['students_evaluated']
          );

          // Filter by roll number if provided
          if (rollNumber != null && rollNumber.trim().isNotEmpty) {
            List<Map<String, dynamic>> filteredResults = allStudents.where((student) {
              String studentRoll = student['roll_number']?.toString().toLowerCase() ?? '';
              String searchRoll = rollNumber.trim().toLowerCase();
              return studentRoll == searchRoll;
            }).toList();

            if (filteredResults.isEmpty) {
              _showErrorSnackBar('No results found for roll number: $rollNumber');
              setState(() => isLoading = false);
              return;
            }

            setState(() {
              results = filteredResults;
              isLoading = false;
            });
          } else {
            setState(() {
              results = allStudents;
              isLoading = false;
            });
          }
        } else {
          throw Exception('Evaluation not found');
        }
      } else {
        throw Exception('Invalid Exam key or evaluation not found');
      }
    } catch (e) {
      setState(() => isLoading = false);
      _showErrorSnackBar('Failed to fetch results: $e');
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchDetailedEvaluationForTeacher(String uniqueKey) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/get_evaluation_result/$uniqueKey'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final evaluationData = data['data']['evaluation_data'];
          List<Map<String, dynamic>> allStudents = List<Map<String, dynamic>>.from(
              evaluationData['students_evaluated']
          );
          return allStudents;
        } else {
          throw Exception('Evaluation not found');
        }
      } else {
        throw Exception('Invalid Exam key or evaluation not found');
      }
    } catch (e) {
      throw Exception('Failed to fetch evaluation details: $e');
    }
  }

  Widget _buildStudentInterface() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE8F5E8), Color(0xFFB8E6B8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.green.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            children: [
              const Icon(
                Icons.key,
                size: 48,
                color: Color(0xFF2E7D32),
              ),
              const SizedBox(height: 16),
              const Text(
                'Get Your Exam Results',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1B5E20),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Enter the exam key provided by your teacher and optionally your roll number to view your exam results',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF388E3C),
                ),
              ),
              const SizedBox(height: 24),

              // Exam Key TextField
              TextField(
                controller: _secretKeyController,
                decoration: InputDecoration(
                  hintText: 'Enter exam key here...',
                  labelText: 'Exam Key (Required)',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: const Icon(Icons.vpn_key, color: Color(0xFF4CAF50)),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                ),
                onSubmitted: (value) => _fetchStudentResult(
                    value,
                    _rollNumberController.text.trim().isEmpty ? null : _rollNumberController.text.trim()
                ),
              ),

              const SizedBox(height: 16),

              // Roll Number TextField
              TextField(
                controller: _rollNumberController,
                decoration: InputDecoration(
                  hintText: 'Enter your roll number (optional)...',
                  labelText: 'Roll Number (Optional)',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: const Icon(Icons.badge, color: Color(0xFF4CAF50)),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                ),
                onSubmitted: (value) => _fetchStudentResult(
                    _secretKeyController.text,
                    value.trim().isEmpty ? null : value.trim()
                ),
              ),

              const SizedBox(height: 12),

              // Info text about roll number
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 20, color: Colors.blue.shade600),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Add your roll number to see only your results, or leave blank to see all results for this exam',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF1565C0),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: isLoading
                    ? null
                    : () => _fetchStudentResult(
                    _secretKeyController.text,
                    _rollNumberController.text.trim().isEmpty ? null : _rollNumberController.text.trim()
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 3,
                ),
                child: isLoading
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
                    : const Text(
                  'View Results',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (results.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              _rollNumberController.text.trim().isNotEmpty
                  ? 'Your Results'
                  : 'All Results for This Exam',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1565C0),
              ),
            ),
          ),
          _buildResultsList(isStudent: true),
        ],
      ],
    );
  }

  Widget _buildTeacherInterface() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE3F2FD), Color(0xFFBBDEFB)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            children: [
              const Icon(
                Icons.school,
                size: 48,
                color: Color(0xFF1565C0),
              ),
              const SizedBox(height: 16),
              const Text(
                'Your Evaluations',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You have ${results.length} evaluation(s)',
                style: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF1976D2),
                ),
              ),
            ],
          ),
        ),
        if (results.isNotEmpty)
          _buildResultsList(isStudent: false)
        else if (!isLoading)
          const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.inbox_outlined,
                  size: 64,
                  color: Colors.grey,
                ),
                SizedBox(height: 16),
                Text(
                  'No evaluations found',
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.grey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildResultsList({required bool isStudent}) {
    return Column(
      children: results.map((result) {
        if (isStudent) {
          // Student view - show individual student results
          return _buildStudentResultCard(result);
        } else {
          // Teacher view - show evaluation summaries
          return _buildTeacherEvaluationCard(result);
        }
      }).toList(),
    );
  }

  Widget _buildStudentResultCard(Map<String, dynamic> student) {
    final rollNumber = student['roll_number'] ?? 'Unknown';
    final correctAnswers = student['correct_answers'] ?? 0;
    final totalQuestions = student['total_questions'] ?? 0;
    final scorePercentage = student['score_percentage'] ?? 0.0;

    Color scoreColor;
    if (scorePercentage >= 90) {
      scoreColor = Colors.green.shade600;
    } else if (scorePercentage >= 70) {
      scoreColor = Colors.orange.shade600;
    } else {
      scoreColor = Colors.red.shade600;
    }

    return Card(
      elevation: 8,
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          // Navigate to detailed result view
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => _buildDetailedStudentResult(student),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [Colors.white, Colors.grey.shade50],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [scoreColor, scoreColor.withOpacity(0.7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Center(
                  child: Text(
                    '${scorePercentage.toInt()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Roll No: $rollNumber',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.check_circle, size: 16, color: Colors.green.shade600),
                        const SizedBox(width: 4),
                        Text('$correctAnswers/$totalQuestions correct'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to view detailed results',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade600,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                color: Colors.grey.shade400,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeacherEvaluationCard(Map<String, dynamic> evaluation) {
    final uniqueKey = evaluation['unique_key'] ?? '';
    final createdAt = evaluation['created_at'] ?? '';
    final totalStudents = evaluation['total_students'] ?? 0;
    final examName = evaluation['exam_name'] ?? 'No Exam Name'; // Fetch the exam name here

    // Format date
    String formattedDate = 'Unknown date';
    try {
      final date = DateTime.parse(createdAt);
      formattedDate = '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      // Keep default value
    }

    return Card(
      elevation: 8,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          // Navigate to detailed results view
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => _buildTeacherDetailedResults(uniqueKey, examName),
            ),
          );
        },
        onLongPress: () {
          // Copy secret key to clipboard on long press
          Clipboard.setData(ClipboardData(text: uniqueKey));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Exam key copied to clipboard!'),
              backgroundColor: Colors.green.shade600,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFFE3F2FD), Color(0xFFBBDEFB)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1565C0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$totalStudents Students',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.content_copy, color: Color(0xFF1565C0), size: 20),
                    onPressed: () {
                      // Copy secret key to clipboard
                      Clipboard.setData(ClipboardData(text: uniqueKey));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Exam key copied to clipboard!'),
                          backgroundColor: Colors.green.shade600,
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text( // New widget to display the exam name
                examName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Evaluation Date: $formattedDate',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0D47A1),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Exam Key: ${uniqueKey.substring(0, 8)}...',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Icon(Icons.visibility, size: 16, color: Color(0xFF1976D2)),
                  SizedBox(width: 4),
                  Text(
                    'Tap to view results • Long press to copy key',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF1976D2),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedStudentResult(Map<String, dynamic> student) {
    final rollNumber = student['roll_number'] ?? 'Unknown';
    final correctAnswers = student['correct_answers'] ?? 0;
    final wrongAnswers = student['wrong_answers'] ?? 0;
    final missingAnswers = student['missing_answers'] ?? 0;
    final totalQuestions = student['total_questions'] ?? 0;
    final scorePercentage = student['score_percentage'] ?? 0.0;
    final evaluationResults = List<Map<String, dynamic>>.from(student['evaluation_results'] ?? []);

    Color scoreColor;
    if (scorePercentage >= 90) {
      scoreColor = Colors.green.shade600;
    } else if (scorePercentage >= 70) {
      scoreColor = Colors.orange.shade600;
    } else {
      scoreColor = Colors.red.shade600;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          'Results for Roll No: $rollNumber',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: scoreColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Score Summary Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [scoreColor, scoreColor.withOpacity(0.8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: scoreColor.withOpacity(0.3),
                    spreadRadius: 1,
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    '${scorePercentage.toInt()}%',
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$correctAnswers out of $totalQuestions correct',
                    style: const TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.green.shade600,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$correctAnswers',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Correct',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.red.shade600,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$wrongAnswers',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Wrong',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade600,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$missingAnswers',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Missing',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Questions and Answers
            ...evaluationResults.map((result) {
              final questionNumber = result['question_number'] ?? 0;
              final questionText = result['question_text'] ?? 'Question not available';
              final correctAnswer = result['correct_answer'] ?? 'N/A';
              final status = result['status'] ?? 'Unknown';

              // Skip the header questions that have duplicate question text
              if (questionText == "GENERAL KNOWLEDGE QUESTION PAPER WITH ANSWERS") {
                return const SizedBox.shrink();
              }

              Color statusColor;
              IconData statusIcon;
              String statusText;

              switch (status.toLowerCase()) {
                case 'correct':
                  statusColor = Colors.green.shade600;
                  statusIcon = Icons.check_circle;
                  statusText = 'Correct';
                  break;
                case 'wrong':
                  statusColor = Colors.red.shade600;
                  statusIcon = Icons.cancel;
                  statusText = 'Wrong';
                  break;
                case 'missing':
                  statusColor = Colors.grey.shade600;
                  statusIcon = Icons.help_outline;
                  statusText = 'Not Answered';
                  break;
                default:
                  statusColor = Colors.grey.shade600;
                  statusIcon = Icons.help_outline;
                  statusText = 'Unknown';
              }

              return Card(
                elevation: 4,
                margin: const EdgeInsets.only(bottom: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: statusColor.withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Question Header
                      Row(
                        children: [
                          Icon(
                            statusIcon,
                            color: statusColor,
                            size: 28,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              statusText,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Question Text
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Question:',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              questionText,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0D47A1),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Correct Answer
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lightbulb_outline,
                              color: Colors.green.shade600,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Correct Answer: ',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                correctAnswer,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Status-specific additional info
                      if (status.toLowerCase() == 'missing') ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, color: Colors.amber.shade600, size: 16),
                              const SizedBox(width: 8),
                              Text(
                                'This question was not answered',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.amber.shade800,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildTeacherDetailedResults(String uniqueKey, String examName) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          examName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E88E5),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.content_copy, color: Colors.white),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: uniqueKey));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Exam key copied to clipboard!'),
                  backgroundColor: Colors.green.shade600,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _fetchDetailedEvaluationForTeacher(uniqueKey),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading results...', style: TextStyle(fontSize: 16)),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 64, color: Colors.red.shade600),
                  const SizedBox(height: 16),
                  Text(
                    'Error loading results',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ),
                ],
              ),
            );
          }

          final students = snapshot.data ?? [];

          if (students.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox_outlined, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No students evaluated',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
          }

          // Calculate class statistics
          double totalPercentage = 0;
          int highestScore = 0;
          int lowestScore = 100;
          for (var student in students) {
            final percentage = (student['score_percentage'] ?? 0.0).toDouble();
            totalPercentage += percentage;
            if (percentage > highestScore) highestScore = percentage.toInt();
            if (percentage < lowestScore) lowestScore = percentage.toInt();
          }
          double averageScore = totalPercentage / students.length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Class Statistics Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1E88E5), Color(0xFF1565C0)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withOpacity(0.3),
                        spreadRadius: 1,
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Class Statistics',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(
                            children: [
                              const Icon(Icons.group, color: Colors.white, size: 32),
                              const SizedBox(height: 8),
                              Text(
                                '${students.length}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const Text(
                                'Students',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Icon(Icons.trending_up, color: Colors.white, size: 32),
                              const SizedBox(height: 8),
                              Text(
                                '${averageScore.toStringAsFixed(1)}%',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const Text(
                                'Average',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Icon(Icons.emoji_events, color: Colors.white, size: 32),
                              const SizedBox(height: 8),
                              Text(
                                '$highestScore%',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const Text(
                                'Highest',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Student Results Header
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Student Results',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Student Cards
                ...students.map((student) => _buildStudentResultCard(student)).toList(),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          userRole == null
              ? 'Loading...'
              : (userRole == 'student' ? 'Student Results' : 'Teacher Dashboard'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: userRole == null
            ? Colors.grey
            : (userRole == 'student'
            ? const Color(0xFF4CAF50)
            : const Color(0xFF1E88E5)),
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          if (userRole == 'teacher')
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _fetchTeacherExams,
            ),
        ],
      ),
      body: isLoading && results.isEmpty
          ? const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading...', style: TextStyle(fontSize: 16)),
          ],
        ),
      )
          : FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          child: userRole == 'student'
              ? _buildStudentInterface()
              : _buildTeacherInterface(),
        ),
      ),
    );
  }
}