# Contributing to undoable_list

Thank you for helping! Bug reports, ideas and pull requests are all welcome.

## Report a bug or suggest an idea

Open an [issue](https://github.com/balacode01/undoable_list/issues/new/choose). For a
bug, a small piece of code that shows the problem helps the most.

For a new feature or a change to the public API, please open an issue **before**
you write code, so that nobody's work is wasted.

## Set up the project

You need a recent stable version of Flutter.

1. Fork the repository on GitHub, then clone your fork:

   ```sh
   git clone https://github.com/YOUR-NAME/undoable_list.git
   cd undoable_list
   flutter pub get
   ```

2. Create a branch:

   ```sh
   git checkout -b fix-short-description
   ```

To try your change in the example app:

```sh
cd example
flutter create --platforms=android,ios .
flutter run
```

Please do not commit the `android` and `ios` folders that this creates.

## Before you open a pull request

Run these in the main folder. GitHub runs the same checks:

```sh
dart format lib test example/lib example/test
flutter analyze
flutter test
```

- Add a test for every bug fix and every new feature.
- Document every new public class and member.
- Add a line to `CHANGELOG.md` if users will notice the change.
- Do not change the version number. That happens at release time.

## Rules for the code

- Import `package:flutter/widgets.dart`, not Material or Cupertino, so that the
  package works in every app.
- Do not add dependencies.
- Keep the code working on the oldest Flutter version in `pubspec.yaml`.
- Every text must be replaceable, for translation.
- Keep pull requests small, with one topic each.

## What happens next

The maintainer reviews each pull request and may ask for changes. Accepted
changes reach pub.dev with the next release.

By contributing, you agree that your work is shared under the
[MIT licence](LICENSE) of this project.
