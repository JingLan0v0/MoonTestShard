///|
fn report_size_hint(value : @testshard.Plan) -> Int32 {
  let mut size = 128
  for shard in value.shards {
    size = size + 54 + shard.worker.length()
    for job in shard.jobs {
      size = size + job.length() + 3
    }
  }
  for job in value.estimated_jobs {
    size = size + job.length() + 3
  }
  size
}

///|
fn write_quoted_report_name(
  buf : StringBuilder,
  name : String,
  first : Bool,
) -> Unit {
  for unit in name.code_units() {
    let code = unit.to_int()
    if code < 32 || code > 126 || code == 34 || code == 92 {
      if !first {
        buf.write_char(',')
      }
      buf.write_string(Json::string(name).stringify())
      return
    }
  }
  if first {
    buf.write_char('"')
  } else {
    buf.write_string(",\"")
  }
  buf.write_string(name)
  buf.write_char('"')
}

///|
fn compact_report(value : @testshard.Plan) -> String {
  let buf = StringBuilder(size_hint=report_size_hint(value))
  buf.write_string("{\"shards\":[")
  let mut first = true
  for shard in value.shards {
    if !first {
      buf.write_char(',')
    }
    first = false
    buf.write_string("{\"worker\":")
    write_quoted_report_name(buf, shard.worker, true)
    buf.write_string(",\"jobs\":[")
    let mut first_job = true
    for job in shard.jobs {
      write_quoted_report_name(buf, job, first_job)
      first_job = false
    }
    buf.write_string("],\"estimated_ms\":")
    buf.write_string(shard.estimated_ms.to_string())
    buf.write_char('}')
  }
  buf.write_string("],\"estimated_jobs\":[")
  let mut first_estimated = true
  for job in value.estimated_jobs {
    write_quoted_report_name(buf, job, first_estimated)
    first_estimated = false
  }
  buf.write_string("],\"makespan_ms\":")
  buf.write_string(value.makespan_ms.to_string())
  buf.write_string(",\"lower_bound_ms\":")
  buf.write_string(value.lower_bound_ms.to_string())
  buf.write_string(",\"within_budget\":")
  match value.within_budget {
    Some(flag) => buf.write_string(if flag { "true" } else { "false" })
    None => buf.write_string("null")
  }
  buf.write_char('}')
  buf.to_string()
}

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
    write_stdout(compact_report(plan) + "\n")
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
