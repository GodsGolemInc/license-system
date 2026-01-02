## BDD Test Framework - t-wada Style
## Simple wrapper around standard unittest for behavior-driven tests
## Provides clear test names and structured output

import std/[unittest, strutils, times]

# Re-export unittest functionality
export unittest

var testSummary*: tuple[suites: int, tests: int, passed: int, failed: int]

template suite*(name: string, body: untyped) =
  ## Start a new test suite (equivalent to describe)
  testSummary.suites += 1
  echo ""
  echo "📦 ", name
  echo "-".repeat(50)
  suite name:
    body

template describe*(name: string, body: untyped) =
  ## Alias for suite (BDD style)
  suite name:
    body

template test*(name: string, body: untyped) =
  ## Test case (equivalent to it)
  test name:
    body

# Assertion aliases for BDD style
template expect*(cond: bool) =
  check(cond)

template expect*(cond: bool, msg: string) =
  require(cond, msg)

template expectEqual*[T](actual, expected: T) =
  check(actual == expected)

template expectNotEqual*[T](actual, notExpected: T) =
  check(actual != notExpected)

template expectTrue*(cond: bool) =
  check(cond == true)

template expectFalse*(cond: bool) =
  check(cond == false)

template expectGreaterThan*[T](actual, minimum: T) =
  check(actual > minimum)

template expectLessThan*[T](actual, maximum: T) =
  check(actual < maximum)

template expectContains*(haystack, needle: string) =
  check(needle in haystack)

template expectRaises*(exc: typedesc, body: untyped) =
  expect exc:
    body

template expectNotNil*[T](value: T) =
  when T is ref or T is ptr:
    check(value != nil)
