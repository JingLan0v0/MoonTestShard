///|
fn main {
  initialize_output()
  let args = arguments()
  if args.length() == 1 && args[0] == "--help" {
    write_stdout(
      "Usage: MoonTestShard <request.json|->\nExit 0 accepted, 1 estimated budget exceeded, 2 invalid request.\n",
    )
    return
  }
  // The history adapter sends estimates on stdin and gives the original
  // manifest its own read, so its size and UTF-8 checks remain unchanged.
  let history = args.length() == 2 &&
    args[0] == "--timing-overrides" &&
    !args[1].has_prefix("-")
  if !history &&
    (args.length() != 1 || (args[0] != "-" && args[0].has_prefix("-"))) {
    write_stderr("Usage: MoonTestShard <request.json|->\n")
    set_exit(2)
    return
  }
  let input = read_utf8(if history { args[1] } else { args[0] })
  if input[0] != "" {
    write_stderr("io: " + input[0] + "\n")
    set_exit(2)
    return
  }
  let timing = if history { read_utf8("-") } else { ["", ""] }
  if timing[0] != "" {
    write_stderr("io: " + timing[0] + "\n")
    set_exit(2)
    return
  }
  try {
    let value = @testshard.parse_json(input[1])
    let request = if history {
      @testshard.read_request_with_timing(
        value,
        @testshard.parse_json(timing[1]),
      )
    } else {
      @testshard.read_request(value)
    }
    let plan = @testshard.plan(request)
    write_stdout(@testshard.report(plan).stringify() + "\n")
    if plan.within_budget == Some(false) {
      set_exit(1)
    }
  } catch {
    @testshard.PlanError(message) => {
      write_stderr("invalid_input: " + message + "\n")
      set_exit(2)
    }
  }
}
