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
  if args.length() != 1 || (args[0] != "-" && args[0].has_prefix("-")) {
    write_stderr("Usage: MoonTestShard <request.json|->\n")
    set_exit(2)
    return
  }
  let input = read_utf8(args[0])
  if input[0] != "" {
    write_stderr("io: " + input[0] + "\n")
    set_exit(2)
    return
  }
  try {
    let request = @testshard.read_request(@testshard.parse_json(input[1]))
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
