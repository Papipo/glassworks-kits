from greeting import greet


def test_greets_by_name():
    assert greet("python") == "hello, python"
