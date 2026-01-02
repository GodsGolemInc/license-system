# Contributing to License System

Thank you for your interest in contributing to the License System project!

## Getting Started

### Prerequisites

- Node.js v18+ (for JavaScript implementation)
- Nim 2.0+ (for Nim implementation)
- Docker (for hybrid implementation)

### Setup

1. Fork the repository
2. Clone your fork:
   ```bash
   git clone https://github.com/YOUR_USERNAME/license-system.git
   cd license-system
   ```
3. Install dependencies for the implementation you want to work on

## Development

### JavaScript Implementation

```bash
cd online/javascript/server
npm install
npm run dev  # Start development server
npm test     # Run tests
```

### Nim Implementation

```bash
cd online/nim/server
nimble install
nimble dev   # Run in development mode
nimble test  # Run tests
```

### Hybrid Implementation

```bash
cd hybrid
docker-compose up --build
```

## Testing

All contributions must include tests:

- Unit tests for new functions
- Integration tests for API changes
- Maintain 80%+ code coverage

### Running Tests

```bash
# JavaScript
cd online/javascript/server && npm test

# Nim
cd online/nim/server && nimble test

# Hybrid
cd hybrid/tests && npm test
```

## Pull Request Process

1. Create a feature branch from `main`
2. Make your changes with tests
3. Ensure all tests pass
4. Update documentation if needed
5. Submit a pull request

### Commit Messages

Use clear, descriptive commit messages:

- `feat: add license transfer endpoint`
- `fix: resolve rate limit bypass issue`
- `docs: update API specification`
- `test: add crypto module tests`

## Code Style

### JavaScript
- Use ES6+ features
- Follow ESLint configuration
- Use meaningful variable names

### Nim
- Follow Nim style guide
- Use descriptive proc names
- Add doc comments for public APIs

## Security

If you discover a security vulnerability, please report it privately to the maintainers. Do not create a public issue.

## License

By contributing, you agree that your contributions will be licensed under the Apache License 2.0.
