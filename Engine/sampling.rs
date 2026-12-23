//! Per-request sampling for the Inferrax UI server.
use rand::{Rng, SeedableRng, rngs::StdRng};
use serde_json::Value;

pub(crate) struct Sampler {
    temperature: f64,
    top_p: f64,
    top_k: usize,
    random: StdRng,
    ranked: Vec<(u32, f32)>,
}

impl Sampler {
    pub(crate) fn parse(body: &Value) -> Result<Option<Self>, String> {
        let number = |name: &str, default: f64| match &body[name] {
            Value::Null => Ok(default),
            v => v.as_f64().ok_or_else(|| format!("{name} must be a number")),
        };
        let temperature = number("temperature", 0.)?;
        let top_p = number("top_p", 1.)?;
        let top_k = match &body["top_k"] {
            Value::Null => 0,
            v => v.as_u64().ok_or("top_k must be a nonnegative integer")? as usize,
        };
        let seed = match &body["seed"] {
            Value::Null => None,
            v => Some(v.as_i64().ok_or("seed must be a signed 64-bit integer")? as u64),
        };
        if !(0.0..=2.0).contains(&temperature) {
            return Err("temperature must be between 0 and 2".into());
        }
        if !(top_p > 0. && top_p <= 1.) {
            return Err("top_p must be greater than 0 and at most 1".into());
        }
        // Keep omitted or zero temperature on the existing greedy GPU path.
        if temperature == 0. {
            return Ok(None);
        }
        Ok(Some(Self {
            temperature,
            top_p,
            top_k,
            random: StdRng::seed_from_u64(seed.unwrap_or_else(rand::random)),
            ranked: Vec::new(),
        }))
    }

    pub(crate) fn next(&mut self, logits: &[f32]) -> Result<u32, String> {
        if logits.is_empty() || !logits.iter().all(|x| x.is_finite()) {
            return Err("invalid sampling logits".into());
        }
        let candidates = &mut self.ranked;
        candidates.clear();
        candidates.extend(logits.iter().enumerate().map(|(i, &x)| (i as u32, x)));
        let by_score =
            |a: &(u32, f32), b: &(u32, f32)| b.1.total_cmp(&a.1).then_with(|| a.0.cmp(&b.0));
        if self.top_k > 0 && self.top_k < candidates.len() {
            candidates.select_nth_unstable_by(self.top_k, by_score);
            candidates.truncate(self.top_k);
        }
        candidates.sort_unstable_by(by_score);
        let peak = candidates[0].1 as f64;
        let mut total = 0.0;
        for (_, score) in candidates.iter_mut() {
            *score = ((*score as f64 - peak) / self.temperature).exp() as f32;
            total += *score as f64;
        }
        let mut mass = 0.0;
        for &(_, weight) in candidates.iter() {
            mass += weight as f64;
            if mass >= total * self.top_p {
                break;
            }
        }
        let mut draw = self.random.random::<f64>() * mass;
        for &(id, weight) in candidates.iter() {
            draw -= weight as f64;
            if draw < 0.0 {
                return Ok(id);
            }
        }
        Ok(candidates[0].0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    #[test]
    fn greedy_and_validation() {
        assert!(Sampler::parse(&json!({})).unwrap().is_none());
        assert!(
            Sampler::parse(&json!({"temperature":0,"seed":42}))
                .unwrap()
                .is_none()
        );
        for bad in [
            json!({"temperature":-1}),
            json!({"top_p":0}),
            json!({"top_k":1.2}),
            json!({"seed":"s"}),
        ] {
            assert!(Sampler::parse(&bad).is_err());
        }
    }
    #[test]
    fn filters_and_repeatability() {
        let sequence = |seed: i64, k: usize, p: f64| {
            let mut s = Sampler::parse(&json!({"temperature":1.0,"seed":seed,"top_k":k,"top_p":p}))
                .unwrap()
                .unwrap();
            (0..128)
                .map(|_| s.next(&[0., 1., 1., 0.]).unwrap())
                .collect::<Vec<_>>()
        };
        let draw = sequence(0, 2, 1.);
        assert!(draw.iter().all(|&i| i == 1 || i == 2));
        assert_eq!(draw, sequence(0, 2, 1.));
        assert_ne!(draw, sequence(-1, 2, 1.));
        assert_eq!(sequence(0, 0, 0.1), vec![1; 128]);
        assert_eq!(sequence(0, 1, 1.), vec![1; 128]);
    }
}
