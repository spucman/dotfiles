package app.shipping;

public class LabelPrinter {

    public String print(
        String name,
        String street,
        String city,
        String zip,
        String country,
        boolean express
    ) {
        String label = name + "\n" + street + "\n" + zip + " " + city + "\n" + country;
        if (express) {
            return label + "\nEXPRESS";
        }
        return label;
    }
}
