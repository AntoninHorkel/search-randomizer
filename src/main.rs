use std::{fmt::Write, fs::File, io::BufReader};

use clap::Parser;
use miette::{Context, IntoDiagnostic, Result};
use rand::seq::IndexedRandom;
use rouille::Response;
use serde::Deserialize;

#[derive(Parser)]
#[command(version, about, long_about = None)]
struct Args {
    #[arg(short, long, default_value = "127.0.0.1")]
    ip: String,
    #[arg(short, long, default_value = "8000")]
    port: String,
    #[arg(short, long, env = "SEARCH_ENGINES")]
    engines: String,
}

#[derive(Deserialize)]
struct Engine {
    url: String,
    enable: Option<bool>,
}

fn main() -> Result<()> {
    miette::set_panic_hook();
    let args = Args::parse();
    let file = File::open(&args.engines)
        .into_diagnostic()
        .wrap_err_with(|| format!("Failed to open file `{}`", args.engines))?;
    let reader = BufReader::new(file);
    let engines: Vec<Engine> = serde_json::from_reader(reader)
        .into_diagnostic()
        .wrap_err_with(|| format!("Failed to parse JSON file `{}`", args.engines))?;
    if engines.is_empty() {
        miette::bail!("At least one search engine must be present in `{}`", args.engines);
    }
    rouille::start_server(format!("{}:{}", args.ip, args.port), move |request| {
        let mut rng = rand::rng();
        // let _ = request
        //     .raw_query_string()
        //     .split("&")
        //     // TODO: filter_map
        //     .filter(|pair| pair.starts_with("engine="))
        //     .map(|pair| pair.split('=').nth(1).unwrap_or(""));
        rouille::router!(request,
            (GET) (/) => {
                Response::html(include_str!("index.html"))
            },
            (GET) (/engines) => {
                if let Some(_engine) = request.get_param("engine") {
                    // TODO
                    Response::redirect_301("/engines")
                } else {
                    Response::html(format!(
                        include_str!("engines.html"),
                        args.engines,
                        engines
                            .iter()
                            .enumerate()
                            .fold(String::new(), |mut output, (index, engine)| {
                                let _ = write!(
                                    output,
                                    "<input type=\"checkbox\" id=\"{}\" name=\"engine\" value=\"{}\" {}><label for=\"{}\">{}</label><br>",
                                    index,
                                    index,
                                    if engine.enable.unwrap_or(true) { "checked" } else { "" },
                                    index,
                                    engine.url,
                                );
                                output
                            })
                    ))
                }
            },
            (GET) (/search) => {
                engines
                    .iter()
                    .filter(|engine| engine.enable.unwrap_or(true))
                    .collect::<Vec<_>>()
                    .choose(&mut rng)
                    .map_or_else(
                        || Response::text("Failed to select search engine").with_status_code(500),
                        |engine| {
                            request.get_param("query").map_or_else(Response::empty_400, |query| {
                                if query.is_empty() {
                                    Response::empty_400()
                                } else {
                                    Response::redirect_301(format!("{}{}", engine.url, query))
                                }
                            })
                        },
                    )
            },
            _ => Response::text("Page not found").with_status_code(404)
        )
    });
}
