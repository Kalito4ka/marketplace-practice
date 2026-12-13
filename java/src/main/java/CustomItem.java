import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;

public class CustomItem extends OrderItem {
    private final CustomTerms terms;

    public CustomItem(int id, int sellerId, int quantity, long price,
                      CustomTerms terms) {
        super(id, sellerId, quantity, price);
        this.terms = terms;
    }

    @Override
    public String getType() {
        return "custom";
    }

    @Override
    public String check(int sellerId) {
        String error = super.check(sellerId);
        if (error != null) return error;
        if (terms == null) return "условия отсутствуют";
        if (!"agreed".equals(terms.status)) return "условия не согласованы";
        if (terms.positionId != id) return "условия относятся к другой позиции";
        if (terms.price != price) return "согласованная цена не совпадает";
        if (terms.parameters == null || terms.parameters.trim().isEmpty()) {
            return "параметры изделия не заполнены";
        }
        if (terms.readyBy == null || terms.readyBy.trim().isEmpty()) {
            return "срок готовности не указан";
        }
        try {
            // Python strptime допускает и 2026-1-2, поэтому здесь тоже M-d.
            DateTimeFormatter format = DateTimeFormatter.ofPattern("uuuu-M-d")
                .withResolverStyle(java.time.format.ResolverStyle.STRICT);
            LocalDate date = LocalDate.parse(terms.readyBy, format);
            if (date.getYear() < 1 || date.getYear() > 9999) {
                return "неверная дата готовности";
            }
        } catch (DateTimeParseException e) {
            return "неверная дата готовности";
        }
        return null;
    }
}
