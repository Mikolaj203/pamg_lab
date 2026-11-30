import 'package:flutter/material.dart';

// Ekran logowania (widget ze stanem, bo korzysta z kontrolerów pól tekstowych)
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  // Kontrolery do odczytu tekstu wpisanego w pola loginu i hasła
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  // Zwolnienie kontrolerów po zamknięciu ekranu
  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // Sprawdzenie danych logowania po kliknięciu przycisku
  void login() {
    String username = usernameController.text;
    String password = passwordController.text;

    if (username == 'admin' && password == '1234') {
      // Dane poprawne – komunikat o sukcesie
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prawidłowe dane logowania')),
      );
      // Przejście do mapy (odkomentuj po dodaniu importu pliku z MapPage)
      // Navigator.pushReplacement(
      //   context,
      //   MaterialPageRoute(builder: (context) => const MapPage()));
    } else {
      // Dane błędne – komunikat o błędzie
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nieprawidłowe dane logowania')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        // Przewijanie, żeby klawiatura nie zasłaniała pól
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Ikona kłódki nad formularzem
              const Icon(Icons.lock_outline, size: 70),
              const SizedBox(height: 30),
              // Nagłówek ekranu
              const Text(
                'Logowanie',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 30),

              // Pole loginu
              TextField(
                controller: usernameController,
                decoration: const InputDecoration(
                  labelText: 'login',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 20),
              // Pole hasła (znaki ukryte)
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                ),
              ),
              const SizedBox(height: 20),

              // Przycisk logowania na całą szerokość
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: login,
                  child: const Padding(
                    padding: EdgeInsets.all(15),
                    child: Text('Log in', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}